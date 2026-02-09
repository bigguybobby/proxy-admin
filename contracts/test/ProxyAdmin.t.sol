// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ProxyAdmin.sol";

contract ImplV1 {
    uint256 public value;
    function set(uint256 v) external { value = v; }
    function version() external pure returns (uint256) { return 1; }
}

contract ImplV2 {
    uint256 public value;
    function set(uint256 v) external { value = v * 2; }
    function version() external pure returns (uint256) { return 2; }
}

contract ProxyAdminTest is Test {
    ProxyAdmin pa;
    ImplV1 v1;
    ImplV2 v2;
    address alice = makeAddr("alice");

    function setUp() public {
        pa = new ProxyAdmin();
        v1 = new ImplV1();
        v2 = new ImplV2();
    }

    // ─── ProxyAdmin ──────────────────────────────────────────────────
    function test_deploy() public {
        address p = pa.deploy(address(v1));
        assertEq(pa.proxyCount(), 1);
        assertEq(pa.proxies(0), p);
    }

    function test_deploy_zeroImpl() public { vm.expectRevert("zero impl"); pa.deploy(address(0)); }
    function test_deploy_notOwner() public { vm.prank(alice); vm.expectRevert("not owner"); pa.deploy(address(v1)); }

    function test_upgrade() public {
        address p = pa.deploy(address(v1));
        // Set value via v1
        ImplV1(p).set(10);
        assertEq(ImplV1(p).value(), 10);
        // Upgrade to v2
        pa.upgrade(p, address(v2));
        assertEq(TransparentProxy(payable(p)).implementation(), address(v2));
    }

    function test_upgrade_notOwner() public {
        address p = pa.deploy(address(v1));
        vm.prank(alice); vm.expectRevert("not owner"); pa.upgrade(p, address(v2));
    }

    function test_changeProxyAdmin() public {
        address p = pa.deploy(address(v1));
        pa.changeProxyAdmin(p, alice);
        assertEq(TransparentProxy(payable(p)).admin(), alice);
    }

    function test_transferOwnership() public {
        pa.transferOwnership(alice);
        assertEq(pa.owner(), alice);
    }

    function test_transferOwnership_zero() public { vm.expectRevert("zero owner"); pa.transferOwnership(address(0)); }

    // ─── TransparentProxy Direct ─────────────────────────────────────
    function test_proxy_constructor_zeroImpl() public { vm.expectRevert("zero impl"); new TransparentProxy(address(0), address(this)); }
    function test_proxy_constructor_zeroAdmin() public { vm.expectRevert("zero admin"); new TransparentProxy(address(v1), address(0)); }

    function test_proxy_upgradeTo_notAdmin() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.prank(alice); vm.expectRevert("not admin"); p.upgradeTo(address(v2));
    }

    function test_proxy_upgradeTo_zeroImpl() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.expectRevert("zero impl"); p.upgradeTo(address(0));
    }

    function test_proxy_upgradeTo_sameImpl() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.expectRevert("same impl"); p.upgradeTo(address(v1));
    }

    function test_proxy_changeAdmin_notAdmin() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.prank(alice); vm.expectRevert("not admin"); p.changeAdmin(alice);
    }

    function test_proxy_changeAdmin_zero() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.expectRevert("zero admin"); p.changeAdmin(address(0));
    }

    function test_proxy_changeAdmin_same() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.expectRevert("same admin"); p.changeAdmin(address(this));
    }

    function test_proxy_adminCantFallback() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        vm.expectRevert("admin cannot fallback");
        ImplV1(address(p)).set(1);
    }

    function test_proxy_delegatecall() public {
        TransparentProxy p = new TransparentProxy(address(v1), address(this));
        // Non-admin can call through
        vm.prank(alice); ImplV1(address(p)).set(42);
        vm.prank(alice); assertEq(ImplV1(address(p)).value(), 42);
    }

    function test_multipleProxies() public {
        pa.deploy(address(v1));
        pa.deploy(address(v2));
        assertEq(pa.proxyCount(), 2);
    }
}
