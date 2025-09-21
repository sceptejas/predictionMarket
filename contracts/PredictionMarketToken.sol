// SPDX-License-Identifier: MIT
   pragma solidity >=0.8.0 <0.9.0;
   
   import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
   import "@openzeppelin/contracts/access/Ownable.sol";
   
   contract PredictionMarketToken is ERC20, Ownable {
       
       constructor(
           string memory _name,
           string memory _symbol,
           address _owner,
           uint256 _initialSupply
       ) ERC20(_name, _symbol) Ownable(_owner) {
           _mint(_owner, _initialSupply);
       }
   
       function mint(address to, uint256 amount) external onlyOwner {
           _mint(to, amount);
       }
   
       function burn(address from, uint256 amount) external onlyOwner {
           _burn(from, amount);
       }
   }