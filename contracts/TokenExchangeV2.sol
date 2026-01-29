// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function decimals() external view returns (uint8);
    function allowance(address owner, address spender) external view returns (uint256);
}

/**
 * @title TokenExchangeV2 - 完善版代币兑换合约
 * @notice 支持可升级、多管理员、限额、白名单、邀请返佣等功能
 */
contract TokenExchangeV2 {
    // ============ 状态变量 ============

    address public owner;
    address public usdtToken;
    address public exchangeToken;
    address public usdtReceiver;

    // 兑换比例 (每1 USDT可兑换多少代币，18位精度)
    uint256 public exchangeRate;

    // 暂停状态
    bool public paused;

    // 最小/最大兑换额度 (USDT, 18位精度)
    uint256 public minExchangeAmount;
    uint256 public maxExchangeAmount;

    // 限时兑换
    uint256 public startTime;
    uint256 public endTime;

    // 每人每日限额
    uint256 public dailyLimitPerUser;
    mapping(address => mapping(uint256 => uint256)) public userDailyExchanged; // user => day => amount

    // 每人总限额
    uint256 public totalLimitPerUser;
    mapping(address => uint256) public userTotalExchanged;

    // 白名单/黑名单
    bool public whitelistEnabled;
    mapping(address => bool) public whitelist;
    mapping(address => bool) public blacklist;

    // 多管理员
    mapping(address => bool) public admins;

    // 邀请返佣 (千分比，如 50 = 5%)
    uint256 public referralRate;
    mapping(address => address) public referrer; // 用户 => 邀请人
    mapping(address => uint256) public referralRewards; // 邀请人 => 累计奖励

    // 阶梯价格
    struct PriceTier {
        uint256 threshold;  // 总兑换量阈值
        uint256 rate;       // 该阶段兑换比例
    }
    PriceTier[] public priceTiers;

    // 统计数据
    uint256 public totalUsdtReceived;
    uint256 public totalTokensExchanged;
    uint256 public totalExchangeCount;
    mapping(address => uint256) public userExchangeCount;

    // 防重入锁
    uint256 private _locked;

    // 升级预留存储槽
    uint256[50] private __gap;

    // ============ 事件 ============

    event TokensPurchased(
        address indexed buyer,
        uint256 usdtAmount,
        uint256 tokenAmount,
        address indexed referrer,
        uint256 referralReward
    );
    event ExchangeRateUpdated(uint256 oldRate, uint256 newRate);
    event Paused(address indexed admin);
    event Unpaused(address indexed admin);
    event AdminAdded(address indexed admin);
    event AdminRemoved(address indexed admin);
    event WhitelistUpdated(address indexed user, bool status);
    event BlacklistUpdated(address indexed user, bool status);
    event LimitsUpdated(uint256 minAmount, uint256 maxAmount, uint256 dailyLimit, uint256 totalLimit);
    event TimeWindowUpdated(uint256 startTime, uint256 endTime);
    event ReferralSet(address indexed user, address indexed referrer);
    event ReferralRewardClaimed(address indexed referrer, uint256 amount);
    event TokensWithdrawn(address indexed token, uint256 amount);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event UsdtReceiverUpdated(address indexed oldReceiver, address indexed newReceiver);

    // ============ 修饰器 ============

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    modifier onlyAdmin() {
        require(admins[msg.sender] || msg.sender == owner, "Not admin");
        _;
    }

    modifier nonReentrant() {
        require(_locked == 0, "Reentrant call");
        _locked = 1;
        _;
        _locked = 0;
    }

    modifier whenNotPaused() {
        require(!paused, "Contract is paused");
        _;
    }

    // ============ 构造函数 ============

    constructor(
        address _usdtToken,
        address _exchangeToken,
        address _usdtReceiver,
        uint256 _exchangeRate
    ) {
        owner = msg.sender;
        admins[msg.sender] = true;
        usdtToken = _usdtToken;
        exchangeToken = _exchangeToken;
        usdtReceiver = _usdtReceiver;
        exchangeRate = _exchangeRate;

        // 默认设置
        minExchangeAmount = 0.01 ether; // 最小 0.01 USDT
        maxExchangeAmount = 10000 ether; // 最大 10000 USDT
        dailyLimitPerUser = 1000 ether; // 每人每日 1000 USDT
        totalLimitPerUser = 10000 ether; // 每人总计 10000 USDT

        // 默认无时间限制
        startTime = 0;
        endTime = type(uint256).max;
    }

    // ============ 核心兑换功能 ============

    /**
     * @notice 兑换代币
     * @param usdtAmount USDT数量
     * @param _referrer 邀请人地址（可选，传0地址表示无邀请人）
     */
    function exchange(uint256 usdtAmount, address _referrer) external nonReentrant whenNotPaused {
        // 检查时间窗口
        require(block.timestamp >= startTime, "Exchange not started");
        require(block.timestamp <= endTime, "Exchange ended");

        // 检查黑名单
        require(!blacklist[msg.sender], "Address is blacklisted");

        // 检查白名单
        if (whitelistEnabled) {
            require(whitelist[msg.sender], "Not in whitelist");
        }

        // 检查额度
        require(usdtAmount >= minExchangeAmount, "Below minimum amount");
        require(usdtAmount <= maxExchangeAmount, "Exceeds maximum amount");

        // 检查每日限额
        uint256 today = block.timestamp / 1 days;
        require(
            userDailyExchanged[msg.sender][today] + usdtAmount <= dailyLimitPerUser,
            "Exceeds daily limit"
        );

        // 检查总限额
        require(
            userTotalExchanged[msg.sender] + usdtAmount <= totalLimitPerUser,
            "Exceeds total limit"
        );

        // 计算兑换数量（考虑阶梯价格）
        uint256 currentRate = getCurrentRate();
        uint256 tokenAmount = (usdtAmount * currentRate) / 1 ether;

        // 检查合约余额
        uint256 contractBalance = IERC20(exchangeToken).balanceOf(address(this));
        require(contractBalance >= tokenAmount, "Insufficient tokens in contract");

        // 设置邀请人（首次兑换时）
        if (_referrer != address(0) && referrer[msg.sender] == address(0) && _referrer != msg.sender) {
            referrer[msg.sender] = _referrer;
            emit ReferralSet(msg.sender, _referrer);
        }

        // 计算邀请返佣
        uint256 referralReward = 0;
        address userReferrer = referrer[msg.sender];
        if (userReferrer != address(0) && referralRate > 0) {
            referralReward = (tokenAmount * referralRate) / 1000;
            if (contractBalance >= tokenAmount + referralReward) {
                referralRewards[userReferrer] += referralReward;
            } else {
                referralReward = 0;
            }
        }

        // 转移 USDT
        require(
            IERC20(usdtToken).transferFrom(msg.sender, usdtReceiver, usdtAmount),
            "USDT transfer failed"
        );

        // 转移代币给用户
        require(
            IERC20(exchangeToken).transfer(msg.sender, tokenAmount),
            "Token transfer failed"
        );

        // 更新统计
        userDailyExchanged[msg.sender][today] += usdtAmount;
        userTotalExchanged[msg.sender] += usdtAmount;
        totalUsdtReceived += usdtAmount;
        totalTokensExchanged += tokenAmount;
        totalExchangeCount++;
        userExchangeCount[msg.sender]++;

        emit TokensPurchased(msg.sender, usdtAmount, tokenAmount, userReferrer, referralReward);
    }

    /**
     * @notice 简化版兑换（无邀请人）
     */
    function exchange(uint256 usdtAmount) external {
        this.exchange(usdtAmount, address(0));
    }

    /**
     * @notice 领取邀请奖励
     */
    function claimReferralReward() external nonReentrant {
        uint256 reward = referralRewards[msg.sender];
        require(reward > 0, "No rewards to claim");

        referralRewards[msg.sender] = 0;
        require(
            IERC20(exchangeToken).transfer(msg.sender, reward),
            "Reward transfer failed"
        );

        emit ReferralRewardClaimed(msg.sender, reward);
    }

    // ============ 查询功能 ============

    /**
     * @notice 获取当前兑换比例（考虑阶梯价格）
     */
    function getCurrentRate() public view returns (uint256) {
        if (priceTiers.length == 0) {
            return exchangeRate;
        }

        for (uint256 i = priceTiers.length; i > 0; i--) {
            if (totalUsdtReceived >= priceTiers[i-1].threshold) {
                return priceTiers[i-1].rate;
            }
        }
        return exchangeRate;
    }

    /**
     * @notice 计算可获得的代币数量
     */
    function calculateTokenAmount(uint256 usdtAmount) external view returns (uint256) {
        uint256 currentRate = getCurrentRate();
        return (usdtAmount * currentRate) / 1 ether;
    }

    /**
     * @notice 获取合约代币余额
     */
    function getContractTokenBalance() external view returns (uint256) {
        return IERC20(exchangeToken).balanceOf(address(this));
    }

    /**
     * @notice 获取用户今日已兑换额度
     */
    function getUserDailyExchanged(address user) external view returns (uint256) {
        uint256 today = block.timestamp / 1 days;
        return userDailyExchanged[user][today];
    }

    /**
     * @notice 获取用户剩余可兑换额度
     */
    function getUserRemainingLimit(address user) external view returns (uint256 dailyRemaining, uint256 totalRemaining) {
        uint256 today = block.timestamp / 1 days;
        dailyRemaining = dailyLimitPerUser > userDailyExchanged[user][today]
            ? dailyLimitPerUser - userDailyExchanged[user][today]
            : 0;
        totalRemaining = totalLimitPerUser > userTotalExchanged[user]
            ? totalLimitPerUser - userTotalExchanged[user]
            : 0;
    }

    /**
     * @notice 获取兑换状态
     */
    function getExchangeStatus() external view returns (
        bool isActive,
        bool isPaused,
        uint256 currentRate,
        uint256 contractBalance,
        uint256 totalExchanged,
        uint256 exchangeCount
    ) {
        isActive = block.timestamp >= startTime && block.timestamp <= endTime;
        isPaused = paused;
        currentRate = getCurrentRate();
        contractBalance = IERC20(exchangeToken).balanceOf(address(this));
        totalExchanged = totalTokensExchanged;
        exchangeCount = totalExchangeCount;
    }

    // ============ 管理功能 ============

    /**
     * @notice 暂停兑换
     */
    function pause() external onlyAdmin {
        paused = true;
        emit Paused(msg.sender);
    }

    /**
     * @notice 恢复兑换
     */
    function unpause() external onlyAdmin {
        paused = false;
        emit Unpaused(msg.sender);
    }

    /**
     * @notice 设置兑换比例
     */
    function setExchangeRate(uint256 newRate) external onlyAdmin {
        require(newRate > 0, "Invalid rate");
        uint256 oldRate = exchangeRate;
        exchangeRate = newRate;
        emit ExchangeRateUpdated(oldRate, newRate);
    }

    /**
     * @notice 设置额度限制
     */
    function setLimits(
        uint256 _minAmount,
        uint256 _maxAmount,
        uint256 _dailyLimit,
        uint256 _totalLimit
    ) external onlyAdmin {
        minExchangeAmount = _minAmount;
        maxExchangeAmount = _maxAmount;
        dailyLimitPerUser = _dailyLimit;
        totalLimitPerUser = _totalLimit;
        emit LimitsUpdated(_minAmount, _maxAmount, _dailyLimit, _totalLimit);
    }

    /**
     * @notice 设置时间窗口
     */
    function setTimeWindow(uint256 _startTime, uint256 _endTime) external onlyAdmin {
        require(_endTime > _startTime, "Invalid time window");
        startTime = _startTime;
        endTime = _endTime;
        emit TimeWindowUpdated(_startTime, _endTime);
    }

    /**
     * @notice 设置阶梯价格
     */
    function setPriceTiers(uint256[] calldata thresholds, uint256[] calldata rates) external onlyAdmin {
        require(thresholds.length == rates.length, "Length mismatch");
        delete priceTiers;
        for (uint256 i = 0; i < thresholds.length; i++) {
            priceTiers.push(PriceTier(thresholds[i], rates[i]));
        }
    }

    /**
     * @notice 设置邀请返佣比例
     */
    function setReferralRate(uint256 _rate) external onlyAdmin {
        require(_rate <= 200, "Rate too high"); // 最高 20%
        referralRate = _rate;
    }

    /**
     * @notice 开启/关闭白名单
     */
    function setWhitelistEnabled(bool enabled) external onlyAdmin {
        whitelistEnabled = enabled;
    }

    /**
     * @notice 批量设置白名单
     */
    function setWhitelist(address[] calldata users, bool status) external onlyAdmin {
        for (uint256 i = 0; i < users.length; i++) {
            whitelist[users[i]] = status;
            emit WhitelistUpdated(users[i], status);
        }
    }

    /**
     * @notice 批量设置黑名单
     */
    function setBlacklist(address[] calldata users, bool status) external onlyAdmin {
        for (uint256 i = 0; i < users.length; i++) {
            blacklist[users[i]] = status;
            emit BlacklistUpdated(users[i], status);
        }
    }

    /**
     * @notice 添加管理员
     */
    function addAdmin(address admin) external onlyOwner {
        admins[admin] = true;
        emit AdminAdded(admin);
    }

    /**
     * @notice 移除管理员
     */
    function removeAdmin(address admin) external onlyOwner {
        admins[admin] = false;
        emit AdminRemoved(admin);
    }

    /**
     * @notice 设置 USDT 接收地址
     */
    function setUsdtReceiver(address _newReceiver) external onlyOwner {
        require(_newReceiver != address(0), "Invalid address");
        address oldReceiver = usdtReceiver;
        usdtReceiver = _newReceiver;
        emit UsdtReceiverUpdated(oldReceiver, _newReceiver);
    }

    /**
     * @notice 提取合约中的代币
     */
    function withdrawTokens(address token, uint256 amount) external onlyOwner {
        require(IERC20(token).transfer(owner, amount), "Transfer failed");
        emit TokensWithdrawn(token, amount);
    }

    /**
     * @notice 提取所有代币
     */
    function withdrawAllTokens(address token) external onlyOwner {
        uint256 balance = IERC20(token).balanceOf(address(this));
        require(IERC20(token).transfer(owner, balance), "Transfer failed");
        emit TokensWithdrawn(token, balance);
    }

    /**
     * @notice 转移所有权
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Invalid address");
        emit OwnershipTransferred(owner, newOwner);
        admins[owner] = false;
        owner = newOwner;
        admins[newOwner] = true;
    }

    /**
     * @notice 紧急提取 BNB（如果有人误转）
     */
    function emergencyWithdrawBNB() external onlyOwner {
        payable(owner).transfer(address(this).balance);
    }

    receive() external payable {}
}
