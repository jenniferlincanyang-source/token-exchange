const { Web3 } = require('web3');
require('dotenv').config();

const compiled = require('./compiled-v2.json');

async function deploy() {
    const web3 = new Web3(process.env.BSC_RPC_URL);

    const account = web3.eth.accounts.privateKeyToAccount('0x' + process.env.PRIVATE_KEY);
    web3.eth.accounts.wallet.add(account);

    console.log('部署账户:', account.address);

    const balance = await web3.eth.getBalance(account.address);
    console.log('BNB 余额:', web3.utils.fromWei(balance, 'ether'), 'BNB');

    if (parseFloat(web3.utils.fromWei(balance, 'ether')) < 0.01) {
        console.error('BNB 余额不足，需要至少 0.01 BNB 用于部署');
        process.exit(1);
    }

    // 构造函数参数
    const usdtToken = process.env.USDT_ADDRESS;
    const exchangeToken = process.env.TOKEN_ADDRESS;
    const usdtReceiver = process.env.RECEIVER_ADDRESS;
    // 1 USDT = 1,000,000 代币 (18位精度)
    const exchangeRate = web3.utils.toWei('1000000', 'ether');

    console.log('\n部署参数:');
    console.log('- USDT 合约:', usdtToken);
    console.log('- 代币合约:', exchangeToken);
    console.log('- USDT 接收地址:', usdtReceiver);
    console.log('- 兑换比例:', '1 USDT =', '1,000,000 代币');

    const contract = new web3.eth.Contract(compiled.abi);

    console.log('\n正在部署 TokenExchangeV2...');

    const deployTx = contract.deploy({
        data: compiled.bytecode,
        arguments: [usdtToken, exchangeToken, usdtReceiver, exchangeRate]
    });

    const gas = await deployTx.estimateGas({ from: account.address });
    console.log('预估 Gas:', gas.toString());

    const deployed = await deployTx.send({
        from: account.address,
        gas: Math.floor(Number(gas) * 1.2),
        gasPrice: await web3.eth.getGasPrice()
    });

    console.log('\n部署成功!');
    console.log('合约地址:', deployed.options.address);
    console.log('\n请将以下地址更新到 .env 文件:');
    console.log(`EXCHANGE_CONTRACT_V2=${deployed.options.address}`);
    console.log('\nBscScan 链接:');
    console.log(`https://bscscan.com/address/${deployed.options.address}`);
}

deploy().catch(console.error);
