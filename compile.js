const solc = require('solc');
const fs = require('fs');
const path = require('path');

const contractPath = path.join(__dirname, 'contracts', 'TokenExchange.sol');
const source = fs.readFileSync(contractPath, 'utf8');

const input = {
    language: 'Solidity',
    sources: {
        'TokenExchange.sol': {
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

const output = JSON.parse(solc.compile(JSON.stringify(input)));

if (output.errors) {
    output.errors.forEach(err => {
        if (err.severity === 'error') {
            console.error(err.formattedMessage);
            process.exit(1);
        }
    });
}

const contract = output.contracts['TokenExchange.sol']['TokenExchange'];
const abi = contract.abi;
const bytecode = '0x' + contract.evm.bytecode.object;

console.log('=== ABI ===');
console.log(JSON.stringify(abi, null, 2));
console.log('\n=== BYTECODE ===');
console.log(bytecode);

// 保存到文件
const outputData = {
    abi: abi,
    bytecode: bytecode
};
fs.writeFileSync(path.join(__dirname, 'compiled.json'), JSON.stringify(outputData, null, 2));
console.log('\n已保存到 compiled.json');
