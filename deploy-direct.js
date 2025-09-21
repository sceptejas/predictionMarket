// Direct deployment script using ethers.js
const { ethers } = require('ethers');
const fs = require('fs');
const path = require('path');

async function main() {
  // Load contract ABI and bytecode
  const contractPath = path.join(__dirname, 'artifacts/contracts/PredictionMarket.sol/PredictionMarket.json');
  const contractJson = JSON.parse(fs.readFileSync(contractPath));
  const abi = contractJson.abi;
  const bytecode = contractJson.bytecode;

  // Connect to Base Sepolia
  const provider = new ethers.JsonRpcProvider('https://sepolia.base.org');
  
  // Use the private key to create a wallet
  const privateKey = '3493546237ff42bc43f8dbe37879ef1d1653392008a7ee5ab94458789cd609eb';
  const wallet = new ethers.Wallet(privateKey, provider);
  
  console.log(`Deploying from address: ${wallet.address}`);
  
  // Create contract factory
  const factory = new ethers.ContractFactory(abi, bytecode, wallet);
  
  // Deploy parameters
  const liquidityProvider = wallet.address;
  const oracle = wallet.address;
  const question = "Will the green car win the race?";
  const initialTokenValue = ethers.parseEther("0.01"); // 0.01 ETH per token
  const initialYesProbability = 50; // 50% initial probability
  const percentageToLock = 10; // Lock 10% of tokens
  const initialLiquidity = ethers.parseEther("0.1"); // 0.1 ETH initial liquidity
  
  console.log("Deploying PredictionMarket contract...");
  
  // Deploy the contract
  const contract = await factory.deploy(
    liquidityProvider,
    oracle,
    question,
    initialTokenValue,
    initialYesProbability,
    percentageToLock,
    { value: initialLiquidity }
  );
  
  await contract.waitForDeployment();
  
  const contractAddress = await contract.getAddress();
  console.log(`PredictionMarket deployed to: ${contractAddress}`);
  console.log(`Transaction hash: ${contract.deploymentTransaction().hash}`);
  
  return contractAddress;
}

main()
  .then((address) => {
    console.log(`Deployment successful! Contract address: ${address}`);
    process.exit(0);
  })
  .catch((error) => {
    console.error("Deployment failed:", error);
    process.exit(1);
  });