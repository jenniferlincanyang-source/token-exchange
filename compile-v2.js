const solc = require('solc');
const fs = require('fs');
const path = require('path');

const contractPath = path.join(__dirname, 'contracts', 'TokenExchangeV2.sol');
const source = fs.readFileSync(contractPath, 'utf8');

const input = {
    language: 'Solidity',
    sources: {
        'TokenExchangeV2.sol': {
            content: source
        }
    },
    settings: {
        optimizer: {
            enabled: true,
            runs: 200
        },
        outputSelection: {
            '*': {
                '*': ['abi', 'evm.bytecode']
            }
        }
    }
};

console.log('正在编译 TokenExchangeV2...');
const output = JSON.parse(solc.compile(JSON.stringify(input)));

if (output.errors) {
    output.errors.forEach(err => {
        console.log(err.severity + ':', err.formattedMessage);
        if (err.severity === 'error') {
            process.exit(1);
        }
    });
}

const contract = output.contracts['TokenExchangeV2.sol']['TokenExchangeV2'];
const abi = contract.abi;
const bytecode = '0x' + contract.evm.bytecode.object;

console.log('编译成功!');
console.log('字节码长度:', bytecode.length);

const outputData = {
    abi: abi,
    bytecode: bytecode
};
fs.writeFileSync(path.join(__dirname, 'compiled-v2.json'), JSON.stringify(outputData, null, 2));
console.log('已保存到 compiled-v2.json');
