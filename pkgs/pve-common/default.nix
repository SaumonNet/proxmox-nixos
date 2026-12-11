{
  lib,
  stdenv,
  fetchgit,
  bash,
  coreutils,
  diffutils,
  dpkg,
  e2fsprogs,
  gnutar,
  iproute2,
  lxc,
  perl5,
  glibc,
  openvswitch,
  pciutils,
  proxmox-backup-client,
  shadow,
  systemd,
  tzdata,
  usbutils,
  util-linux,
  bzip2,
  gzip,
  xz,
  replaceVars,
  pve-update-script,
}:

let
  perlDeps = with perl5.pkgs; [
    AnyEvent
    Carp
    Clone
    CryptOpenSSLRSA
    CryptOpenSSLRandom
    PathTools
    DataDumper
    TimeDate
    DevelCycle
    #DigestMD5
    DigestSHA
    Encode
    EncodeLocale
    #Exporter
    FilePath
    #FileTemp
    FilesysDf
    GetoptLong
    HTTPMessage
    IOStringy
    IO
    IOSocketIP
    JSON
    #libwwwperl
    LinuxInotify2
    LWPProtocolHttps
    ScalarListUtils
    MIMEBase32
    NetDBus
    NetIP
    perlldap
    NetSSLeay
    NetAddrIP
    Socket
    #Storable
    StringShellQuote
    SysSyslog
    TextParsewords
    #TextTabsWrap
    TimeHiRes
    TimeLocal
    URI
    YAMLLibYAML
  ];
in

perl5.pkgs.toPerlModule (
  stdenv.mkDerivation rec {
    pname = "pve-common";
    version = "9.2.1";

    src = fetchgit {
      url = "git://git.proxmox.com/git/${pname}.git";
      rev = "f665029eac78022e81810ab2e44eace57ade13fb";
      hash = "sha256-dbx62D2ePcmSp1TiGVqQ0cdhOdJ7LwP4ZM/vAaXUAfA=";
    };

    sourceRoot = "${src.name}/src";

    patches = [
      (replaceVars ./0001-ss_fix_path.patch {
        sspath = "${iproute2}/bin/";
      })

      (replaceVars ./0003-pci-id-path.patch {
        pciutils = "${pciutils}";
      })

      # PVE tickets historically use SHA-1 with PKCS#1 v1.5 signatures. Stock
      # Proxmox's Crypt::OpenSSL::RSA 0.35-1.1 keeps SHA-1 as its module default
      # and patches sign/verify to leave padding unspecified, retaining OpenSSL's
      # PKCS#1 signing default. Nixpkgs' 0.41 instead defaults to SHA-256 and PSS.
      # Select the wire format explicitly so tickets remain compatible with stock
      # Proxmox nodes.
      ./0004-select-ticket-signature-mode.patch
    ];

    propagatedBuildInputs = [
      bash
      coreutils
      diffutils
      dpkg
      e2fsprogs
      gnutar
      iproute2
      lxc
      proxmox-backup-client
      shadow
      systemd
      usbutils
      util-linux
      bzip2
      gzip
      xz
    ]
    ++ perlDeps;

    makeFlags = [
      "PREFIX=$(out)"
      "PERLDIR=$(out)/${perl5.libPrefix}/${perl5.version}"
    ];

    postInstall =
      let
        includeHeaders =
          "{sys,bits,}/syscall.h "
          + (
            if (stdenv.buildPlatform.system == "x86_64-linux") then
              "asm/unistd{,_64}.h"
            else
              "asm{,-generic}/{unistd,bitsperlong}.h"
          );
      in
      ''
        for h in ${includeHeaders}; do
          ${perl5}/bin/h2ph -d $out ${glibc.dev}/include/$h
          mkdir -p $out/include/$(dirname $h)
          mv $out${glibc.dev}/include/''${h%.h}.ph $out/include/$(dirname $h)
        done
        mv $out/_h2ph_pre.ph $out/include
        cp -r $out/include/* $out/${perl5.libPrefix}/${perl5.version}
        rm -r $out/{nix,include}
      '';

    postFixup = ''
      find $out/lib -type f | xargs sed -i \
        -e "/ENV{'PATH'}/d" \
        -e "s|ovs-vsctl|${openvswitch}/bin/ovs-vsctl|" \
        -e "s|/usr/share/zoneinfo|${tzdata}/share/zoneinfo|" \
        -Ee "s|(/usr)?/s?bin/||"

      substituteInPlace $out/${perl5.libPrefix}/${perl5.version}/PVE/Tools.pm \
        --replace-fail "['dpkg', '--print-architecture']" \
        "['${dpkg}/bin/dpkg', '--print-architecture']"

      # Prepend the store bin dirs to PATH before exec'ing a child so that
      # execvp can resolve bare commands (e.g. mkfs.ext4, lxc-usernsexec, tar,
      # newuidmap) that are missing from the daemon unit PATHs. The compression
      # tools (xz/gzip/bzip2) are needed because tar is invoked with -J/-z/-j
      # and execs them as a grandchild to decompress the CT archive.
      # The guard makes this idempotent: run_command() is called constantly by
      # the daemons, and unconditionally prepending would grow PATH without
      # bound until execve fails with E2BIG (MAX_ARG_STRLEN).
      sed -i '/open3(\$writer, \$reader, \$error, @\$cmd)/i\            $ENV{PATH} = (index(($ENV{PATH} // ""), "${e2fsprogs}/bin:") == 0) ? $ENV{PATH} : "${e2fsprogs}/bin:${lxc}/bin:${gnutar}/bin:${shadow}/bin:${util-linux}/bin:${iproute2}/bin:${xz}/bin:${gzip}/bin:${bzip2}/bin:" . ($ENV{PATH} // "");' $out/${perl5.libPrefix}/${perl5.version}/PVE/Cmd.pm
    '';

    passthru.updateScript = pve-update-script {
      extraArgs = [
        "--deb-name"
        "libpve-common-perl"
      ];
    };

    meta = with lib; {
      description = "Proxmox Project's Common Perl Code";
      homepage = "https://git.proxmox.com/?p=pve-common.git";
      license = licenses.agpl3Plus;
      maintainers = with maintainers; [
        camillemndn
        julienmalka
      ];
      platforms = platforms.linux;
    };
  }
)
