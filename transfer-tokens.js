const { Web3 } = require('web3');
require('dotenv').config();

async function transferTokens() {
    const web3 = new Web3(process.env.BSC_RPC_URL);

    const account = web3.eth.accounts.privateKeyToAccount('0x' + process.env.PRIVATE_KEY);
    web3.eth.accounts.wallet.add(account);

    const tokenAddress = process.env.TOKEN_ADDRESS;
    const contractV2 = '0xa9D51c27cd087b4fae85F602537df789059CAEB7';

    const tokenABI = [
        {
            "constant": true,
            "inputs": [{"name": "account", "type": "address"}],
            "name": "balanceOf",
            "outputs": [{"name": "", "type": "uint256"}],
            "type": "function"
        },
        {
            "constant": false,
            "inputs": [{"name": "to", "type": "address"}, {"name": "amount", "type": "uint256"}],
            "name": "transfer",
            "outputs": [{"name": "", "type": "bool"}],
            "type": "function"
        },
        {
            "constant": true,
            "inputs": [],
            "name": "decimals",
            "outputs": [{"name": "", "type": "uint8"}],
            "type": "function"
        }
    ];

    const tokenContract = new web3.eth.Contract(tokenABI, tokenAddress);

    // 查询余额
    const myBalance = await tokenContract.methods.balanceOf(account.address).call();
    const contractBalance = await tokenContract.methods.balanceOf(contractV2).call();
    const decimals = await tokenContract.methods.decimals().call();

    console.log('代币合约:', tokenAddress);
    console.log('V2 兑换合约:', contractV2);
    console.log('');
    console.log('我的代币余额:', web3.utils.fromWei(myBalance, 'ether'));
    console.log('合约当前代币余额:', web3.utils.fromWei(contractBalance, 'ether'));

    if (BigInt(myBalance) === 0n) {
        console.log('\n你的钱包没有代币可转入');
        return;
    }

    // 转入全部代币
    console.log('\n正在转入代币到合约...');

    const tx = await tokenContract.methods.transfer(contractV2, myBalance).send({
        from: account.address,
        gas: 100000,
        gasPrice: await web3.eth.getGasPrice()
    });

    console.log('交易哈希:', tx.transactionHash);

    // 再次查询
    const newContractBalance = await tokenContract.methods.balanceOf(contractV2).call();
    console.log('\n转入后合约代币余额:', web3.utils.fromWei(newContractBalance, 'ether'));
    console.log('\n完成!');
}

transferTokens().catch(console.error);
