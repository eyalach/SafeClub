// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract SafeClub is Ownable, ReentrancyGuard {

    // ====== MEMBRES ======
    mapping(address => bool) private members;
    uint256 public memberCount;

    event MemberAdded(address member);
    event MemberRemoved(address member);

    // ====== COFFRE-FORT ======
    event FundsReceived(address from, uint256 amount);
    event FundsSent(address to, uint256 amount);

    // ====== PROPOSITIONS ======
    struct Proposal {
        uint256 id;
        uint256 amount;
        address payable recipient;
        string description;
        uint256 deadline;
        bool executed;
        uint256 votesFor;
        uint256 votesAgainst;
        mapping(address => bool) hasVoted;
    }

    Proposal[] public proposals;

    event ProposalCreated(
        uint256 id,
        uint256 amount,
        address recipient,
        uint256 deadline,
        string description
    );

    event Voted(uint256 proposalId, address voter, bool support);
    event ProposalExecuted(uint256 proposalId);

    constructor() Ownable(msg.sender) {
        members[msg.sender] = true;
        memberCount = 1;
    }

    // ====== GESTION DES MEMBRES ======

    function addMember(address _member) external onlyOwner {
        require(_member != address(0), "Adresse invalide");
        require(!members[_member], "Deja membre");

        members[_member] = true;
        memberCount++;
        emit MemberAdded(_member);
    }

    function removeMember(address _member) external onlyOwner {
        require(members[_member], "Pas membre");

        members[_member] = false;
        memberCount--;
        emit MemberRemoved(_member);
    }

    function isMember(address _addr) public view returns (bool) {
        return members[_addr];
    }

    // ====== COFFRE-FORT ETH ======

    receive() external payable {
        emit FundsReceived(msg.sender, msg.value);
    }

    function getBalance() external view returns (uint256) {
        return address(this).balance;
    }

    // ====== PROPOSITIONS ======

    function createProposal(
        uint256 _amount,
        address payable _recipient,
        string calldata _description,
        uint256 _durationInSeconds
    ) external {
        require(isMember(msg.sender), "Pas membre");
        require(_amount > 0, "Montant invalide");
        require(_recipient != address(0), "Destinataire invalide");
        require(_durationInSeconds > 0, "Duree invalide");

        uint256 proposalId = proposals.length;
        proposals.push();

        Proposal storage p = proposals[proposalId];
        p.id = proposalId;
        p.amount = _amount;
        p.recipient = _recipient;
        p.description = _description;
        p.deadline = block.timestamp + _durationInSeconds;
        p.executed = false;

        emit ProposalCreated(
            proposalId,
            _amount,
            _recipient,
            p.deadline,
            _description
        );
    }

    function getProposalCount() external view returns (uint256) {
        return proposals.length;
    }

    // ====== VOTES ======

    function vote(uint256 _proposalId, bool _support) external {
        require(isMember(msg.sender), "Pas membre");
        require(_proposalId < proposals.length, "Proposition inexistante");

        Proposal storage p = proposals[_proposalId];

        require(block.timestamp < p.deadline, "Vote termine");
        require(!p.hasVoted[msg.sender], "Deja vote");

        p.hasVoted[msg.sender] = true;

        if (_support) {
            p.votesFor++;
        } else {
            p.votesAgainst++;
        }

        emit Voted(_proposalId, msg.sender, _support);
    }

    function getVotes(uint256 _proposalId)
        external
        view
        returns (uint256 forVotes, uint256 againstVotes)
    {
        Proposal storage p = proposals[_proposalId];
        return (p.votesFor, p.votesAgainst);
    }

    // ====== EXÉCUTION ======

    function executeProposal(uint256 _proposalId)
        external
        nonReentrant
    {
        require(_proposalId < proposals.length, "Proposition inexistante");

        Proposal storage p = proposals[_proposalId];

        require(block.timestamp >= p.deadline, "Deadline non atteinte");
        require(!p.executed, "Deja executee");
        require(p.votesFor > p.votesAgainst, "Proposition rejetee");
        require(address(this).balance >= p.amount, "Solde insuffisant");

        p.executed = true;

        (bool success, ) = p.recipient.call{value: p.amount}("");
        require(success, "Echec du paiement");

        emit FundsSent(p.recipient, p.amount);
        emit ProposalExecuted(_proposalId);
    }
}
