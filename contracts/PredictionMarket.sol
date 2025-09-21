// SPDX-License-Identifier: MIT
pragma solidity >=0.8.0 <0.9.0;

import "@openzeppelin/contracts/access/Ownable.sol";
import "./PredictionMarketToken.sol";

contract PredictionMarket is Ownable {
    
    // Custom errors
    error PredictionMarket__InsufficientETH();
    error PredictionMarket__InvalidTokenAmount();
    error PredictionMarket__InsufficientTokenBalance();
    error PredictionMarket__AlreadyReported();
    error PredictionMarket__NotReported();
    error PredictionMarket__MarketOwnerCannotTrade();
    error PredictionMarket__InsufficientCollateral();
    error PredictionMarket__TransferFailed();

    // Enums
    enum Outcome {
        Yes,
        No
    }

    // Immutable variables (set once in constructor)
    address public immutable i_oracle;
    uint256 public immutable i_initialTokenValue;
    PredictionMarketToken public immutable i_yesToken;
    PredictionMarketToken public immutable i_noToken;
    string public i_question;

    // State variables that can change
    uint256 public s_ethCollateral;
    uint256 public s_lpTradingRevenue;
    bool public s_isReported;
    address public s_winningTokenAddress;

    // Events
    event LiquidityAdded(uint256 amount, uint256 newYesTokens, uint256 newNoTokens);
    event LiquidityRemoved(uint256 amount, uint256 burnedYesTokens, uint256 burnedNoTokens);
    event OutcomeReported(Outcome outcome, address oracle);
    event MarketResolved(uint256 collateralWithdrawn, uint256 tradingRevenueWithdrawn);
    event TokensPurchased(address buyer, Outcome outcome, uint256 amount, uint256 cost);
    event TokensSold(address seller, Outcome outcome, uint256 amount, uint256 payout);
    event WinningTokensRedeemed(address redeemer, uint256 amount, uint256 payout);

    // Modifiers
    modifier validTokenAmount(uint256 _amount) {
        if (_amount == 0) revert PredictionMarket__InvalidTokenAmount();
        _;
    }

    modifier predictionNotReported() {
        if (s_isReported) revert PredictionMarket__AlreadyReported();
        _;
    }

    modifier predictionReported() {
        if (!s_isReported) revert PredictionMarket__NotReported();
        _;
    }

    modifier notMarketOwner() {
        if (msg.sender == owner()) revert PredictionMarket__MarketOwnerCannotTrade();
        _;
    }

    constructor(
        address _liquidityProvider,
        address _oracle,
        string memory _question,
        uint256 _initialTokenValue,
        uint256 _initialYesProbability,
        uint256 _percentageToLock
    ) Ownable(_liquidityProvider) payable {
        // CHECKPOINT 2 & 3: Set up basic variables and deploy tokens
        
        // Store immutable variables
        i_oracle = _oracle;
        i_question = _question;
        i_initialTokenValue = _initialTokenValue;
        
        // Calculate how many tokens we can support with the ETH sent
        uint256 initialTokenAmount = msg.value / _initialTokenValue;
        
        // Deploy the Yes and No token contracts
        i_yesToken = new PredictionMarketToken(
            "Yes",           // Token name
            "Y",            // Token symbol
            address(this),   // Owner is this contract
            initialTokenAmount  // Initial supply
        );
        
        i_noToken = new PredictionMarketToken(
            "No",           // Token name
            "N",            // Token symbol
            address(this),   // Owner is this contract
            initialTokenAmount  // Initial supply
        );
        
        // Initialize state variables
        s_ethCollateral = msg.value;
        s_lpTradingRevenue = 0;
        s_isReported = false;
        
        // CHECKPOINT 3: Lock some tokens to set initial probability
        // Calculate locked tokens based on probability and lock percentage
        uint256 lockedYes = (initialTokenAmount * _initialYesProbability * _percentageToLock * 2) / 10000;
        uint256 lockedNo = (initialTokenAmount * (100 - _initialYesProbability) * _percentageToLock * 2) / 10000;
        
        // Transfer locked tokens to the liquidity provider (market owner)
        i_yesToken.transfer(_liquidityProvider, lockedYes);
        i_noToken.transfer(_liquidityProvider, lockedNo);
    }

    // CHECKPOINT 4: Liquidity functions
    function addLiquidity() external payable onlyOwner predictionNotReported validTokenAmount(msg.value) {
        // Calculate how many new tokens to mint
        uint256 newTokenAmount = msg.value / i_initialTokenValue;
        
        // Mint new tokens to this contract
        i_yesToken.mint(address(this), newTokenAmount);
        i_noToken.mint(address(this), newTokenAmount);
        
        // Add ETH to collateral
        s_ethCollateral += msg.value;
        
        emit LiquidityAdded(msg.value, newTokenAmount, newTokenAmount);
    }

    function removeLiquidity(uint256 _ethAmount) external onlyOwner predictionNotReported validTokenAmount(_ethAmount) {
        // Check if we have enough collateral
        if (_ethAmount > s_ethCollateral) revert PredictionMarket__InsufficientCollateral();
        
        // Calculate tokens to burn
        uint256 tokensToBurn = _ethAmount / i_initialTokenValue;
        
        // Check if contract has enough tokens to burn
        (uint256 yesReserve, uint256 noReserve) = _getCurrentReserves();
        if (tokensToBurn > yesReserve || tokensToBurn > noReserve) {
            revert PredictionMarket__InsufficientTokenBalance();
        }
        
        // Burn the tokens
        i_yesToken.burn(address(this), tokensToBurn);
        i_noToken.burn(address(this), tokensToBurn);
        
        // Remove ETH from collateral
        s_ethCollateral -= _ethAmount;
        
        // Send ETH back to owner
        (bool success,) = payable(owner()).call{value: _ethAmount}("");
        if (!success) revert PredictionMarket__TransferFailed();
        
        emit LiquidityRemoved(_ethAmount, tokensToBurn, tokensToBurn);
    }

    // CHECKPOINT 5: Oracle function
    function report(Outcome _outcome) external predictionNotReported {
        // Only oracle can call this
        require(msg.sender == i_oracle, "Only oracle can report");
        
        // Mark as reported
        s_isReported = true;
        
        // Set winning token
        if (_outcome == Outcome.Yes) {
            s_winningTokenAddress = address(i_yesToken);
        } else {
            s_winningTokenAddress = address(i_noToken);
        }
        
        emit OutcomeReported(_outcome, msg.sender);
    }

    // CHECKPOINT 6: Market resolution
    function resolveMarketAndWithdraw() external onlyOwner predictionReported {
        PredictionMarketToken winningToken = getWinningToken();
        PredictionMarketToken losingToken = (winningToken == i_yesToken) ? i_noToken : i_yesToken;
        
        // Calculate collateral from losing tokens (they become worthless)
        uint256 losingTokensOutstanding = losingToken.totalSupply() - losingToken.balanceOf(address(this)) - losingToken.balanceOf(owner());
        uint256 collateralFromLosingTokens = losingTokensOutstanding * i_initialTokenValue;
        
        // Get trading revenue
        uint256 tradingRevenue = s_lpTradingRevenue;
        uint256 totalWithdraw = collateralFromLosingTokens + tradingRevenue;
        
        // Reset trading revenue and reduce collateral
        s_lpTradingRevenue = 0;
        s_ethCollateral -= collateralFromLosingTokens;
        
        // Send ETH to owner
        (bool success,) = payable(owner()).call{value: totalWithdraw}("");
        if (!success) revert PredictionMarket__TransferFailed();
        
        emit MarketResolved(collateralFromLosingTokens, tradingRevenue);
    }

    // HELPER FUNCTIONS
    function _getCurrentReserves() internal view returns (uint256 yesReserve, uint256 noReserve) {
        yesReserve = i_yesToken.balanceOf(address(this));
        noReserve = i_noToken.balanceOf(address(this));
    }

    function _calculateProbability(uint256 _yesTokensSold, uint256 _noTokensSold) internal view returns (uint256) {
        uint256 yesLocked = i_yesToken.balanceOf(owner());
        uint256 noLocked = i_noToken.balanceOf(owner());
        
        uint256 totalActivity = _yesTokensSold + _noTokensSold + yesLocked + noLocked;
        if (totalActivity == 0) return 50;
        
        return ((_yesTokensSold + yesLocked) * 100) / totalActivity;
    }

    function _calculatePriceInEth(Outcome _outcome, uint256 _amount, bool _isBuy) internal view returns (uint256) {
        (uint256 yesReserve, uint256 noReserve) = _getCurrentReserves();
        
        uint256 yesTotalSupply = i_yesToken.totalSupply();
        uint256 noTotalSupply = i_noToken.totalSupply();
        uint256 yesTokensSold = yesTotalSupply - yesReserve - i_yesToken.balanceOf(owner());
        uint256 noTokensSold = noTotalSupply - noReserve - i_noToken.balanceOf(owner());
        
        uint256 probabilityBefore = _calculateProbability(yesTokensSold, noTokensSold);
        
        uint256 probabilityAfter;
        if (_outcome == Outcome.Yes) {
            if (_isBuy) {
                probabilityAfter = _calculateProbability(yesTokensSold + _amount, noTokensSold);
            } else {
                probabilityAfter = _calculateProbability(yesTokensSold - _amount, noTokensSold);
            }
        } else {
            if (_isBuy) {
                probabilityAfter = _calculateProbability(yesTokensSold, noTokensSold + _amount);
            } else {
                probabilityAfter = _calculateProbability(yesTokensSold, noTokensSold - _amount);
            }
        }
        
        uint256 avgProbability;
        if (_outcome == Outcome.Yes) {
            avgProbability = (probabilityBefore + probabilityAfter) / 2;
        } else {
            avgProbability = (100 - probabilityBefore + 100 - probabilityAfter) / 2;
        }
        
        return (i_initialTokenValue * avgProbability * _amount) / 100;
    }

    // GETTER FUNCTIONS
    function getWinningToken() public view returns (PredictionMarketToken) {
        if (!s_isReported) {
            return PredictionMarketToken(address(0));
        }
        return PredictionMarketToken(s_winningTokenAddress);
    }

    function getBuyPriceInEth(Outcome _outcome, uint256 _amount) external view returns (uint256) {
        return _calculatePriceInEth(_outcome, _amount, true);
    }

    function getSellPriceInEth(Outcome _outcome, uint256 _amount) external view returns (uint256) {
        return _calculatePriceInEth(_outcome, _amount, false);
    }

    function getPrediction() public view returns (
        string memory question,
        uint256 yesTokenPrice,
        uint256 noTokenPrice,
        uint256 yesProbability,
        uint256 noProbability,
        uint256 yesReserve,
        uint256 noReserve,
        uint256 ethCollateral,
        uint256 lpTradingRevenue,
        bool isReported,
        address winningTokenAddress
    ) {
        /// Checkpoint 3 ///
        (uint256 yesRes, uint256 noRes) = _getCurrentReserves();
        
        uint256 yesTotalSupply = i_yesToken.totalSupply();
        uint256 noTotalSupply = i_noToken.totalSupply();
        uint256 yesTokensSold = yesTotalSupply - yesRes - i_yesToken.balanceOf(owner());
        uint256 noTokensSold = noTotalSupply - noRes - i_noToken.balanceOf(owner());
        
        uint256 yesProb = _calculateProbability(yesTokensSold, noTokensSold);
        
        return (
            i_question,
            (i_initialTokenValue * yesProb) / 100,
            (i_initialTokenValue * (100 - yesProb)) / 100,
            yesProb,
            100 - yesProb,
            yesRes,
            noRes,
            s_ethCollateral,
            s_lpTradingRevenue,
            /// Checkpoint 5 ///
            s_isReported,
            s_winningTokenAddress
        );
    }

    // CHECKPOINT 8: Trading functions
    function buyTokensWithETH(Outcome _outcome, uint256 _amount) external payable predictionNotReported notMarketOwner validTokenAmount(_amount) {
        PredictionMarketToken token = (_outcome == Outcome.Yes) ? i_yesToken : i_noToken;
        
        // Check if contract has enough tokens
        uint256 tokenBalance = token.balanceOf(address(this));
        if (_amount > tokenBalance) revert PredictionMarket__InsufficientTokenBalance();
        
        // Check if user sent correct ETH amount
        uint256 requiredETH = this.getBuyPriceInEth(_outcome, _amount);
        if (msg.value != requiredETH) revert PredictionMarket__InsufficientETH();
        
        // Add to trading revenue
        s_lpTradingRevenue += msg.value;
        
        // Transfer tokens to buyer
        token.transfer(msg.sender, _amount);
        
        emit TokensPurchased(msg.sender, _outcome, _amount, msg.value);
    }

    function sellTokensForEth(Outcome _outcome, uint256 _amount) external predictionNotReported notMarketOwner validTokenAmount(_amount) {
        PredictionMarketToken token = (_outcome == Outcome.Yes) ? i_yesToken : i_noToken;
        
        // Check if user has enough tokens
        uint256 userBalance = token.balanceOf(msg.sender);
        if (_amount > userBalance) revert PredictionMarket__InsufficientTokenBalance();
        
        // Calculate ETH to pay
        uint256 ethToPay = this.getSellPriceInEth(_outcome, _amount);
        
        // Check if contract has enough ETH
        if (ethToPay > s_lpTradingRevenue) revert PredictionMarket__InsufficientCollateral();
        
        // Transfer tokens from user to contract
        token.transferFrom(msg.sender, address(this), _amount);
        
        // Reduce trading revenue
        s_lpTradingRevenue -= ethToPay;
        
        // Send ETH to user
        (bool success,) = payable(msg.sender).call{value: ethToPay}("");
        if (!success) revert PredictionMarket__TransferFailed();
        
        emit TokensSold(msg.sender, _outcome, _amount, ethToPay);
    }

    // CHECKPOINT 9: Redemption
    function redeemWinningTokens(uint256 _amount) external predictionReported notMarketOwner validTokenAmount(_amount) {
        PredictionMarketToken winningToken = getWinningToken();
        
        // Check if user has enough winning tokens
        uint256 userBalance = winningToken.balanceOf(msg.sender);
        if (_amount > userBalance) revert PredictionMarket__InsufficientTokenBalance();
        
        // Calculate payout
        uint256 payout = _amount * i_initialTokenValue;
        
        // Check if contract has enough ETH
        if (payout > s_ethCollateral) revert PredictionMarket__InsufficientCollateral();
        
        // Transfer and burn tokens
        winningToken.transferFrom(msg.sender, address(this), _amount);
        winningToken.burn(address(this), _amount);
        
        // Reduce collateral
        s_ethCollateral -= payout;
        
        // Send ETH to user
        (bool success,) = payable(msg.sender).call{value: payout}("");
        if (!success) revert PredictionMarket__TransferFailed();
        
        emit WinningTokensRedeemed(msg.sender, _amount, payout);
    }
}