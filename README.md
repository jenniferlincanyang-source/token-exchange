# USDT 兑换代币项目

## 项目结构

```
兑换智能合约/
├── contracts/
│   └── TokenExchange.sol    # 兑换智能合约
├── frontend/
│   └── public/
│       └── index.html       # 前端页面
└── README.md
```

## 合约配置

- **代币合约**: `0x4a0ad8f5083eb382bb4a4a334f1774955adce758`
- **USDT 合约**: `0x55d398326f99059fF775485246999027B3197955`
- **USDT 接收地址**: `0x888985591fcf29c3e4d15dfb822e3ce7b61dd013`
- **兑换比例**: 0.01 USDT = 10,000 代币 (即 1 USDT = 1,000,000 代币)

## 部署步骤

### 方法一: 使用 Remix IDE (推荐)

1. 打开 [Remix IDE](https://remix.ethereum.org/)

2. 创建新文件 `TokenExchange.sol`，复制 `contracts/TokenExchange.sol` 的内容

3. 编译合约:
   - 选择 Solidity 版本 0.8.19
   - 点击 "Compile"

4. 部署合约:
   - 选择 "Injected Provider - MetaMask"
   - 确保 MetaMask 连接到 BSC 主网
   - 在 Deploy 区域填入构造函数参数:
     ```
     _usdtToken: 0x55d398326f99059fF775485246999027B3197955
     _exchangeToken: 0x4a0ad8f5083eb382bb4a4a334f1774955adce758
     _usdtReceiver: 0x888985591fcf29c3e4d15dfb822e3ce7b61dd013
     ```
   - 点击 "Deploy" 并在 MetaMask 确认交易

5. 记录部署后的合约地址

### 方法二: 使用 Hardhat

```bash
# 安装依赖
npm install --save-dev hardhat @nomicfoundation/hardhat-toolbox

# 初始化 Hardhat
npx hardhat init

# 配置 hardhat.config.js 添加 BSC 网络
# 部署合约
npx hardhat run scripts/deploy.js --network bsc
```

## 部署后配置

1. **向合约转入代币**: 将要兑换的代币转入部署的合约地址

2. **更新前端配置**: 编辑 `frontend/public/index.html`，找到以下代码:
   ```javascript
   EXCHANGE_CONTRACT: '部署后填入合约地址',
   ```
   替换为实际部署的合约地址

## 运行前端

### 本地测试
```bash
cd frontend/public
# 使用任意 HTTP 服务器
python3 -m http.server 8080
# 或
npx serve .
```

然后访问 http://localhost:8080

### 部署到服务器

将 `frontend/public/index.html` 上传到任意 Web 服务器或静态托管服务:
- GitHub Pages
- Vercel
- Netlify
- 自有服务器

## 合约功能

| 函数 | 说明 |
|------|------|
| `exchange(uint256 usdtAmount)` | 用户调用进行兑换 |
| `calculateTokenAmount(uint256)` | 计算可获得的代币数量 |
| `getContractTokenBalance()` | 查询合约代币余额 |
| `setUsdtReceiver(address)` | 更新 USDT 接收地址 (仅 owner) |
| `withdrawTokens(address, uint256)` | 提取合约中的代币 (仅 owner) |
| `transferOwnership(address)` | 转移合约所有权 (仅 owner) |

## 安全提醒

1. 部署前请在 BSC 测试网测试
2. 确保代币合约地址正确
3. 妥善保管部署钱包的私钥
4. 建议在 BscScan 上验证合约源码
