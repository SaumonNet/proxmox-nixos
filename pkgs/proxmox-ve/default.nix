{
  lib,
  buildEnv,
  lxc,
  linstor-client,
  pve-access-control,
  pve-cluster,
  pve-container,
  pve-firewall,
  pve-ha-manager,
  pve-manager,
  pve-qemu-server,
  pve-storage,
  termproxy,
  vncterm,
  wget,
  util-linux,
  enableLinstor ? false,
}:

buildEnv rec {
  name = "proxmox-ve-${pve-manager.version}";

  paths = [
    # PVE's perl code shells out to the lxc tools (lxc-info, lxc-stop, ...);
    # expose them on the system PATH.
    lxc
    pve-access-control
    pve-cluster
    pve-container
    pve-firewall
    (pve-ha-manager.override { inherit enableLinstor; })
    (pve-manager.override { inherit enableLinstor; })
    pve-qemu-server
    (pve-storage.override { inherit enableLinstor; })
    termproxy
    vncterm
    wget
    util-linux
  ]
  ++ lib.optionals enableLinstor [ linstor-client ];

  meta = with lib; {
    description = "A complete, open-source server management platform for enterprise virtualization";
    homepage = "https://proxmox.com/proxmox-virtual-environment/";
    license = licenses.AND (concatMap (pkg: toList pkg.meta.license) paths);
    maintainers = with maintainers; [
      camillemndn
      julienmalka
    ];
    platforms = platforms.linux;
  };
}
