import { HardhatRuntimeEnvironment } from "hardhat/types";
import { DeployFunction } from "hardhat-deploy/types";
import { Contract } from "ethers";

const deployPredictionMarket: DeployFunction = async function (hre: HardhatRuntimeEnvironment) {
  const { deployer } = await hre.getNamedAccounts();
  const { deploy } = hre.deployments;

  // Deploy parameters
  const liquidityProvider = deployer; // The deployer will be the liquidity provider
  const oracle = deployer; // For simplicity, the deployer is also the oracle
  const question = "Will the green car win the race?";
  const initialTokenValue = hre.ethers.parseEther("0.01"); // 0.01 ETH per token
  const initialYesProbability = 50; // 50% initial probability
  const percentageToLock = 10; // Lock 10% of tokens to simulate initial probability
  const initialLiquidity = hre.ethers.parseEther("1"); // 1 ETH initial liquidity

  console.log("Deploying PredictionMarket with the following parameters:");
  console.log("- Liquidity Provider:", liquidityProvider);
  console.log("- Oracle:", oracle);
  console.log("- Question:", question);
  console.log("- Initial Token Value:", hre.ethers.formatEther(initialTokenValue), "ETH");
  console.log("- Initial Yes Probability:", initialYesProbability, "%");
  console.log("- Percentage to Lock:", percentageToLock, "%");
  console.log("- Initial Liquidity:", hre.ethers.formatEther(initialLiquidity), "ETH");

  await deploy("PredictionMarket", {
    from: deployer,
    args: [
      liquidityProvider,
      oracle,
      question,
      initialTokenValue,
      initialYesProbability,
      percentageToLock,
    ],
    value: initialLiquidity.toString(),
    log: true,
    autoMine: true,
  });

  // Get the deployed contract to interact with it after deploying
  const predictionMarket = await hre.ethers.getContract<Contract>("PredictionMarket", deployer);
  console.log("👋 Initial prediction market state:");
  
  try {
    const prediction = await predictionMarket.getPrediction();
    console.log("📊 Question:", prediction[0]);
    console.log("💚 Yes Token Price:", hre.ethers.formatEther(prediction[1]), "ETH");
    console.log("❤️ No Token Price:", hre.ethers.formatEther(prediction[2]), "ETH");
    console.log("📈 Yes Probability:", prediction[3].toString(), "%");
    console.log("📉 No Probability:", prediction[4].toString(), "%");
  } catch (error) {
    console.log("Could not fetch initial state - this is normal if functions aren't implemented yet");
  }
};

export default deployPredictionMarket;

// Tags are useful if you have multiple deploy files and only want to run one of them.
deployPredictionMarket.tags = ["PredictionMarket"];