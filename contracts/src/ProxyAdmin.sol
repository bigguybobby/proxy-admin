// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title TransparentProxy — Admin-controlled upgradeable proxy
contract TransparentProxy {
    bytes32 private constant IMPL_SLOT = bytes32(uint256(keccak256("eip1967.proxy.implementation")) - 1);
    bytes32 private constant ADMIN_SLOT = bytes32(uint256(keccak256("eip1967.proxy.admin")) - 1);

    event Upgraded(address indexed implementation);
    event AdminChanged(address indexed oldAdmin, address indexed newAdmin);

    constructor(address _impl, address _admin) {
        require(_impl != address(0), "zero impl");
        require(_admin != address(0), "zero admin");
        _setImpl(_impl);
        _setAdmin(_admin);
    }

    fallback() external payable {
        if (msg.sender == _getAdmin()) {
            // Admin calls go to proxy management
            revert("admin cannot fallback");
        }
        _delegate(_getImpl());
    }

    receive() external payable {}

    function upgradeTo(address _newImpl) external {
        require(msg.sender == _getAdmin(), "not admin");
        require(_newImpl != address(0), "zero impl");
        require(_newImpl != _getImpl(), "same impl");
        _setImpl(_newImpl);
        emit Upgraded(_newImpl);
    }

    function changeAdmin(address _newAdmin) external {
        require(msg.sender == _getAdmin(), "not admin");
        require(_newAdmin != address(0), "zero admin");
        require(_newAdmin != _getAdmin(), "same admin");
        emit AdminChanged(_getAdmin(), _newAdmin);
        _setAdmin(_newAdmin);
    }

    function implementation() external view returns (address) { return _getImpl(); }
    function admin() external view returns (address) { return _getAdmin(); }

    function _delegate(address impl) internal {
        assembly {
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
            case 0 { revert(0, returndatasize()) }
            default { return(0, returndatasize()) }
        }
    }

    function _getImpl() internal view returns (address impl) {
        bytes32 slot = IMPL_SLOT;
        assembly { impl := sload(slot) }
    }

    function _setImpl(address impl) internal {
        bytes32 slot = IMPL_SLOT;
        assembly { sstore(slot, impl) }
    }

    function _getAdmin() internal view returns (address adm) {
        bytes32 slot = ADMIN_SLOT;
        assembly { adm := sload(slot) }
    }

    function _setAdmin(address adm) internal {
        bytes32 slot = ADMIN_SLOT;
        assembly { sstore(slot, adm) }
    }
}

/// @title ProxyAdmin — Manage multiple transparent proxies
contract ProxyAdmin {
    address public owner;
    address[] public proxies;

    event ProxyDeployed(address indexed proxy, address indexed impl);
    event OwnerChanged(address indexed oldOwner, address indexed newOwner);

    modifier onlyOwner() { require(msg.sender == owner, "not owner"); _; }

    constructor() { owner = msg.sender; }

    function deploy(address _impl) external onlyOwner returns (address) {
        require(_impl != address(0), "zero impl");
        TransparentProxy p = new TransparentProxy(_impl, address(this));
        proxies.push(address(p));
        emit ProxyDeployed(address(p), _impl);
        return address(p);
    }

    function upgrade(address _proxy, address _newImpl) external onlyOwner {
        TransparentProxy(payable(_proxy)).upgradeTo(_newImpl);
    }

    function changeProxyAdmin(address _proxy, address _newAdmin) external onlyOwner {
        TransparentProxy(payable(_proxy)).changeAdmin(_newAdmin);
    }

    function transferOwnership(address _new) external onlyOwner {
        require(_new != address(0), "zero owner");
        emit OwnerChanged(owner, _new);
        owner = _new;
    }

    function proxyCount() external view returns (uint256) { return proxies.length; }
}
