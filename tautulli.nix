{ pkgs, ... }:

# Tautulli, Plex monitoring and statistics, from nixpkgs. It keeps its
# settings in config.ini and its history in SQLite under /var/lib/tautulli.
# Before each start the stack sets only the listen address, the port and
# Enable HTTP Proxy (needed behind Caddy), and on a new install sets the
# route's URL as the base URL. It reaches Plex in this stack at localhost
# port 32400.

let
  port = 8181;
  dataDir = "/var/lib/tautulli";
  configFile = "${dataDir}/config.ini";
  dumpDir = "/var/backup/tautulli";

  python = pkgs.python3.withPackages (ps: [ ps.configobj ]);

  prepare = pkgs.writeText "tautulli-prepare.py" ''
    import os
    import sys

    from configobj import ConfigObj

    path = sys.argv[1]
    def secret(name):
        try:
            with open("/run/secrets/" + name) as f:
                return f.read().strip()
        except FileNotFoundError:
            return ""

    url = secret("HOMELAB_URL_TAUTULLI")
    if not url:
        domain = secret("HOMELAB_DOMAIN")
        url = "https://tautulli." + domain if domain else ""

    new = not os.path.exists(path)
    conf = ConfigObj(path, encoding="utf-8", default_encoding="utf-8")
    # Tautulli treats a config file missing any of these four sections as cut short.
    for section in ("General", "Advanced", "PMS", "Monitoring"):
        conf.setdefault(section, {})
    general = conf["General"]

    if new and url:
        general["http_base_url"] = url

    general["http_host"] = "0.0.0.0"
    general["http_port"] = "${toString port}"
    general["http_proxy"] = "1"

    conf.write()
  '';

  # A copy of the database, made with SQLite's backup API, so a backup never
  # holds it caught halfway through a write.
  dumpDb = pkgs.writeShellScript "tautulli-dump" ''
    set -eu
    install -d -m 0700 ${dumpDir}
    db=${dataDir}/tautulli.db
    if [ ! -f "$db" ]; then
      echo "no database yet"
      exit 0
    fi
    rm -f ${dumpDir}/tautulli.db.new
    ${pkgs.sqlite}/bin/sqlite3 "$db" ".backup '${dumpDir}/tautulli.db.new'"
    mv ${dumpDir}/tautulli.db.new ${dumpDir}/tautulli.db
  '';
in
{
  users.users.tautulli = {
    isSystemUser = true;
    group = "tautulli";
    home = dataDir;
  };
  users.groups.tautulli = { };

  services.tautulli = {
    enable = true;
    inherit dataDir configFile port;
    user = "tautulli";
    group = "tautulli";
  };

  systemd.services.tautulli = {
    # Stopped at the same time as Plex, Tautulli waited about 10 seconds
    # to close its websocket to a server already shutting down. Ordered
    # after Plex, it stops first, while Plex still answers.
    after = [
      "network-online.target"
      "plex.service"
    ];
    wants = [ "network-online.target" ];
    serviceConfig.ExecStartPre = [
      "+${pkgs.writeShellScript "tautulli-prepare" ''
        set -eu
        umask 077
        ${pkgs.coreutils}/bin/install -d -m 0750 -o tautulli -g tautulli ${dataDir}
        ${python}/bin/python3 -I ${prepare} ${configFile}
        ${pkgs.coreutils}/bin/chown tautulli:tautulli ${configFile}
      ''}"
    ];
  };

  systemd.services.tautulli-dump = {
    description = "Copy Tautulli's database for a backup";
    path = [ pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = dumpDb;
    };
  };

  environment.systemPackages = [ pkgs.sqlite ];
}
