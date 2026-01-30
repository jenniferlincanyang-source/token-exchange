const https = require('https');
const fs = require('fs');
const path = require('path');
const { Web3 } = require('web3');

const API_KEY = '55I764JXUTAAKX5GKPC1RW7SNEQU9RUA1B';
const CONTRACT_ADDRESS = '0xa9D51c27cd087b4fae85F602537df789059CAEB7';

// 读取合约源码
const sourceCode = fs.readFileSync(path.join(__dirname, 'contracts', 'TokenExchangeV2.sol'), 'utf8');

// 构造函数参数 (ABI 编码)
// constructor(address _usdtToken, address _exchangeToken, address _usdtReceiver, uint256 _exchangeRate)
const web3 = new Web3();
const exchangeRate = web3.utils.toWei('1000000', 'ether');
const constructorArgs = web3.eth.abi.encodeParameters(
    ['address', 'address', 'address', 'uint256'],
    [
        '0x55d398326f99059fF775485246999027B3197955', // USDT
        '0x4a0ad8f5083eb382bb4a4a334f1774955adce758', // Token
        '0x888985591fcf29c3e4d15dfb822e3ce7b61dd013', // Receiver
        exchangeRate
    ]
).slice(2); // 去掉 0x 前缀

const params = new URLSearchParams({
    module: 'contract',
    action: 'verifysourcecode',
    contractaddress: CONTRACT_ADDRESS,
    sourceCode: sourceCode,
    codeformat: 'solidity-single-file',
    contractname: 'TokenExchangeV2',
    compilerversion: 'v0.8.19+commit.7dd6d404',
    optimizationUsed: 1,
    runs: 200,
    constructorArguements: constructorArgs,
    licenseType: 3
});

const postData = params.toString();

const options = {
    hostname: 'api.etherscan.io',
    port: 443,
    path: '/v2/api?chainid=56&apikey=' + API_KEY,
    method: 'POST',
    headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Content-Length': Buffer.byteLength(postData)
    }
};

console.log('正在提交 V2 合约验证请求...');
console.log('合约地址:', CONTRACT_ADDRESS);

const req = https.request(options, (res) => {
    let data = '';
    res.on('data', (chunk) => data += chunk);
    res.on('end', () => {
        console.log('响应:', data);
        try {
            const result = JSON.parse(data);
            if (result.status === '1') {
                console.log('\n验证请求已提交，GUID:', result.result);
                setTimeout(() => checkStatus(result.result), 10000);
            } else {
                console.log('提交结果:', result.result || result.message);
            }
        } catch (e) {
            console.log('解析失败');
        }
    });
});

req.on('error', (e) => console.error('请求错误:', e));
req.write(postData);
req.end();

function checkStatus(guid) {
    const url = `https://api.etherscan.io/v2/api?chainid=56&apikey=${API_KEY}&module=contract&action=checkverifystatus&guid=${guid}`;

    https.get(url, (res) => {
        let data = '';
        res.on('data', (chunk) => data += chunk);
        res.on('end', () => {
            try {
                const result = JSON.parse(data);
                console.log('验证状态:', result.result);

                if (result.result === 'Pending in queue') {
                    console.log('等待中，10秒后再次检查...');
                    setTimeout(() => checkStatus(guid), 10000);
                } else if (result.result && result.result.includes('Pass')) {
                    console.log('\n✅ 合约验证成功！');
                    console.log('查看: https://bscscan.com/address/' + CONTRACT_ADDRESS + '#code');
                }
            } catch (e) {
                console.log('响应:', data);
            }
        });
    });
}
