const https = require('https');
const fs = require('fs');
const path = require('path');

const API_KEY = '55I764JXUTAAKX5GKPC1RW7SNEQU9RUA1B';
const CONTRACT_ADDRESS = '0xfc2e1B3320F1eE11dbB7d33DaDAbEDC6a64dcf2E';

// 读取合约源码
const sourceCode = fs.readFileSync(path.join(__dirname, 'contracts', 'TokenExchange.sol'), 'utf8');

// 构造函数参数 (ABI 编码)
const constructorArgs = '00000000000000000000000055d398326f99059ff775485246999027b31979550000000000000000000000004a0ad8f5083eb382bb4a4a334f1774955adce758000000000000000000000000888985591fcf29c3e4d15dfb822e3ce7b61dd013';

const params = new URLSearchParams({
    module: 'contract',
    action: 'verifysourcecode',
    contractaddress: CONTRACT_ADDRESS,
    sourceCode: sourceCode,
    codeformat: 'solidity-single-file',
    contractname: 'TokenExchange',
    compilerversion: 'v0.8.19+commit.7dd6d404',
    optimizationUsed: 1,
    runs: 200,
    constructorArguements: constructorArgs,
    licenseType: 3
});

const postData = params.toString();

// V2 API 使用 api.etherscan.io/v2/api?chainid=56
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

console.log('正在提交合约验证请求 (Etherscan V2 API)...');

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
