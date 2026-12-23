// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {LIPIdentityEngine} from "../src/LIPIdentityEngine.sol";

contract LIPIdentityEngineTest is Test {
    LIPIdentityEngine internal engine;
    address internal admin = address(0xA11CE);
    address internal alice = address(0xB0B);

    function setUp() public {
        vm.prank(admin);
        engine = new LIPIdentityEngine(admin);
    }

    function _mint() internal returns (uint256 tokenId) {
        vm.prank(admin);
        tokenId = engine.mintIdentity(alice, "ipfs://identity/1");
    }

    function _advanceOneLevel(uint256 tokenId) internal {
        (,, uint256 requiredHigh, uint256 requiredLow) = engine.getXPState(tokenId);
        vm.prank(admin);
        engine.grantExperience512(tokenId, requiredHigh, requiredLow);
        vm.prank(alice);
        engine.levelUp(tokenId);
    }

    function testMintStartsAtLevelFive() public {
        uint256 tokenId = _mint();
        assertEq(engine.ownerOf(tokenId), alice);
        assertEq(engine.levelOf(tokenId), 5);
        assertEq(engine.xpRequiredForNextLevel(tokenId), 100);
        assertEq(engine.xpRequiredHighForNextLevel(tokenId), 0);
    }

    function testXPLevelUpDoublesNextThreshold() public {
        uint256 tokenId = _mint();
        vm.prank(admin);
        engine.grantExperience(tokenId, 100);
        vm.prank(alice);
        engine.levelUp(tokenId);

        assertEq(engine.levelOf(tokenId), 6);
        assertEq(engine.experienceOf(tokenId), 0);
        assertEq(engine.xpRequiredForNextLevel(tokenId), 200);
        assertEq(engine.xpRequiredHighForNextLevel(tokenId), 0);
    }

    function testExperienceCarryIntoHighLimb() public {
        uint256 tokenId = _mint();
        vm.startPrank(admin);
        engine.grantExperience(tokenId, type(uint256).max);
        engine.grantExperience(tokenId, 1);
        vm.stopPrank();

        (uint256 high, uint256 low,,) = engine.getXPState(tokenId);
        assertEq(high, 1);
        assertEq(low, 0);
    }

    function testGrantExperience512RejectsOverflow() public {
        uint256 tokenId = _mint();
        vm.startPrank(admin);
        engine.grantExperience512(tokenId, type(uint256).max, type(uint256).max);
        vm.expectRevert(LIPIdentityEngine.XPOverflow.selector);
        engine.grantExperience(tokenId, 1);
        vm.stopPrank();
    }

    function testLevel500MilestoneIsReachableWithExactDoubling() public {
        uint256 tokenId = _mint();

        // Level 5 -> 500 is 495 exact threshold spends. The test funds each
        // threshold using both limbs, so it exercises progression past 2^256.
        for (uint256 i = 0; i < 495; i++) {
            _advanceOneLevel(tokenId);
        }

        assertEq(engine.levelOf(tokenId), 500);
        assertTrue(engine.isTransformed(tokenId));
        assertEq(engine.transformationCount(tokenId), 1);

        (uint256 xpHigh, uint256 xpLow, uint256 requiredHigh, uint256 requiredLow) =
            engine.getXPState(tokenId);
        assertEq(xpHigh, 0);
        assertEq(xpLow, 0);
        assertGt(requiredHigh, 0);
        assertGt(requiredLow, 0);
    }

    function testTraitRequiresLevelAndCanBeEquipped() public {
        uint256 tokenId = _mint();
        vm.prank(admin);
        uint256 traitId = engine.defineTrait(
            keccak256("AURA"),
            keccak256("AURA_SLOT"),
            "Silver Aura",
            "ipfs://traits/silver-aura",
            5,
            3
        );

        vm.prank(alice);
        engine.applyTrait(tokenId, traitId);
        assertEq(engine.tokenTraitInSlot(tokenId, keccak256("AURA_SLOT")), traitId);
    }

    function testAbilityLevelGateAndCooldown() public {
        uint256 tokenId = _mint();
        vm.prank(admin);
        uint256 abilityId = engine.defineAbility("Pulse", "ipfs://abilities/pulse", 5, 60);

        vm.prank(alice);
        engine.useAbility(tokenId, abilityId, keccak256("test-context"));

        vm.prank(alice);
        vm.expectRevert();
        engine.useAbility(tokenId, abilityId, keccak256("second-use"));
    }

    function testNonHolderCannotLevelUp() public {
        uint256 tokenId = _mint();
        vm.prank(admin);
        engine.grantExperience(tokenId, 100);
        vm.prank(admin);
        vm.expectRevert();
        engine.levelUp(tokenId);
    }
}
