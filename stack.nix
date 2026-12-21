{ config, lib, pkgs, ... }:

# Plex and Jellyfin, which show the same libraries, and WatchState, which
# keeps what you watched in step between them. Plex clients on the LAN also
# connect straight to port 32400 on the homelab host, which forwards it here
# (the manifest's port grant). They find Plex by GDM, and DLNA players by
# SSDP, through the host's relay (the discovery grants); Plex's DLNA server
# answers on 32469. The homelab daemon's host module gives the media group
# the libraries' gid and opens the ports.
{
  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "plexmediaserver" ];

  users.groups.media = { };

  services.plex.enable = true;
  users.users.plex.extraGroups = [ "media" ];

  # Plex Media Server runs inside bubblewrap, which is the unit's main
  # process and was started with --die-with-parent. systemd's stop signal
  # reached bubblewrap as well, which died of it and took the server down
  # with SIGKILL before it had stopped its DLNA server or closed its
  # database. The DLNA server ignores SIGQUIT and SIGTERM, so a stop waited
  # out the 90-second timeout. Ask the server alone to quit, wait for it,
  # then end any helper it left running: SIGTERM, and SIGKILL 5 seconds on.
  systemd.services.plex.serviceConfig.ExecStop = pkgs.writeShellScript "plex-stop" ''
    PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.procps ]}
    server=$(pgrep -P "$MAINPID" -x 'Plex Media Serv') || exit 0
    kill -QUIT "$server"
    for _ in $(seq 600); do
      kill -0 "$MAINPID" 2>/dev/null || break
      sleep 0.1
    done
    read -r cgroup </proc/self/cgroup
    procs=/sys/fs/cgroup''${cgroup#0::}/cgroup.procs
    leftover() {
      left=()
      while read -r pid; do
        [ "$pid" = $$ ] || left+=("$pid")
      done <"$procs"
      [ ''${#left[@]} -gt 0 ]
    }
    for signal in TERM KILL; do
      leftover || exit 0
      echo "Sending SIG$signal to what Plex left running: ''${left[*]}"
      kill -"$signal" "''${left[@]}" 2>/dev/null
      for _ in $(seq 50); do
        leftover || exit 0
        sleep 0.1
      done
    done
  '';

  # The drivers Jellyfin's ffmpeg opens for VAAPI: Mesa for AMD, and Intel's
  # for Broadwell and later. It converts some HDR, such as HLG, with OpenCL,
  # for which Intel has one driver up to 11th generation graphics and one
  # after. Both name their file intel-neo.icd, so the older one gets another
  # name. Plex downloads its own drivers.
  hardware.graphics = {
    enable = true;
    extraPackages = [
      pkgs.intel-media-driver
      pkgs.intel-compute-runtime
      (pkgs.runCommand "intel-opencl-legacy1" { } ''
        install -Dm644 ${pkgs.intel-compute-runtime-legacy1}/etc/OpenCL/vendors/intel-neo.icd \
          $out/etc/OpenCL/vendors/intel-neo-legacy1.icd
      '')
    ];
  };

  services.jellyfin.enable = true;
  users.users.jellyfin.extraGroups = [ "media" ];

  # Transcode folders, for Plex's and Jellyfin's transcoder settings, in
  # the manifest's scratch folder: RAM when the host can spare it, else
  # disk, and empty at every start. The /run paths are the folders these
  # settings named before; they lead to the new ones.
  systemd.tmpfiles.rules = [
    "d /var/cache/transcode/plex     0755 plex     media -"
    "d /var/cache/transcode/jellyfin 0755 jellyfin media -"
    "L+ /run/plex-transcode     - - - - /var/cache/transcode/plex"
    "L+ /run/jellyfin-transcode - - - - /var/cache/transcode/jellyfin"
    "d /var/lib/watchstate     0755 1000     1000  -"
  ];

  # WatchState reaches Plex and Jellyfin through their routes, like any
  # client; set them up in its web UI.
  virtualisation.podman.enable = true;
  virtualisation.oci-containers.backend = "podman";
  virtualisation.oci-containers.containers.watchstate = {
    image = "ghcr.io/arabcoders/watchstate:v1.11.1@sha256:72c6d13772418b029ea03c764227156fa736e4e834d751fc2dc2dff6ed99c7b5";
    ports = [ "8088:8080" ];
    volumes = [ "/var/lib/watchstate:/config" ];
    environment = {
      TZ = config.time.timeZone or "UTC";
      WS_GUID_PATH_ENABLED = "1";
      WS_CRON_IMPORT = "1";
      WS_CRON_EXPORT = "1";
    };
    # The image's own user.
    extraOptions = [ "--user=1000:1000" ];
  };
}
