// Simple script to deploy PredictionMarket contract to Base Sepolia
const hre = require("hardhat");

async function main() {
  console.log("Deploying PredictionMarket to Base Sepolia...");

  // Get the deployer account
  const [deployer] = await hre.ethers.getSigners();
  console.log("Deploying with account:", deployer.address);

  // Deploy parameters
  const liquidityProvider = deployer.address;
  const oracle = deployer.address;
  const question = "Will the green car win the race?";
  const initialTokenValue = hre.ethers.parseEther("0.01"); // 0.01 ETH per token
  const initialYesProbability = 50; // 50% initial probability
  const percentageToLock = 10; // Lock 10% of tokens to simulate initial probability
  const initialLiquidity = hre.ethers.parseEther("0.1"); // 0.1 ETH initial liquidity

  // Deploy the contract
  const PredictionMarket = await hre.ethers.getContractFactory("PredictionMarket");
  const predictionMarket = await PredictionMarket.deploy(
    liquidityProvider,
    oracle,
    question,
    initialTokenValue,
    initialYesProbability,
    percentageToLock,
    { value: initialLiquidity }
  );

  await predictionMarket.waitForDeployment();
  
  console.log("PredictionMarket deployed to:", await predictionMarket.getAddress());
  console.log("Transaction hash:", predictionMarket.deploymentTransaction().hash);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });