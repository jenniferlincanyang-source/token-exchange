// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function decimals() external view returns (uint8);
    function allowance(address owner, address spender) external view returns (uint256);
}

contract TokenExchange {
    address public owner;
    address public usdtToken;
    address public exchangeToken;
    address public usdtReceiver;

    // 兑换比例: 0.01 USDT = 10000 代币
    // 即 1 USDT = 1,000,000 代币
    uint256 public constant EXCHANGE_RATE = 1000000;

    event TokensPurchased(address indexed buyer, uint256 usdtAmount, uint256 tokenAmount);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event TokensWithdrawn(address indexed token, uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    constructor(
        address _usdtToken,
        address _exchangeToken,
        address _usdtReceiver
    ) {
        owner = msg.sender;
        usdtToken = _usdtToken;
        exchangeToken = _exchangeToken;
        usdtReceiver = _usdtReceiver;
    }

    function exchange(uint256 usdtAmount) external {
        require(usdtAmount > 0, "Amount must be greater than 0");

        // 计算可获得的代币数量
        // USDT 有 18 位小数 (BSC上), 代币假设也是 18 位小数
        uint256 tokenAmount = usdtAmount * EXCHANGE_RATE;

        // 检查合约是否有足够的代币
        uint256 contractBalance = IERC20(exchangeToken).balanceOf(address(this));
        require(contractBalance >= tokenAmount, "Insufficient tokens in contract");

        // 从用户转移 USDT 到接收地址
        bool usdtSuccess = IERC20(usdtToken).transferFrom(msg.sender, usdtReceiver, usdtAmount);
        require(usdtSuccess, "USDT transfer failed");

        // 转移代币给用户
        bool tokenSuccess = IERC20(exchangeToken).transfer(msg.sender, tokenAmount);
        require(tokenSuccess, "Token transfer failed");

        emit TokensPurchased(msg.sender, usdtAmount, tokenAmount);
    }

    // 计算用户可以获得多少代币
    function calculateTokenAmount(uint256 usdtAmount) external pure returns (uint256) {
        return usdtAmount * EXCHANGE_RATE;
    }

    // 获取合约中的代币余额
    function getContractTokenBalance() external view returns (uint256) {
        return IERC20(exchangeToken).balanceOf(address(this));
    }

    // 更新 USDT 接收地址
    function setUsdtReceiver(address _newReceiver) external onlyOwner {
        require(_newReceiver != address(0), "Invalid address");
        usdtReceiver = _newReceiver;
    }

    // 提取合约中的代币 (仅限 owner)
    function withdrawTokens(address token, uint256 amount) external onlyOwner {
        require(IERC20(token).transfer(owner, amount), "Transfer failed");
        emit TokensWithdrawn(token, amount);
    }

    // 转移所有权
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Invalid address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}
