{ pkgs, ... }:

# With JELLYFIN_INTERNET_ONLY set to yes, Jellyfin cannot open connections to
# the host or to private addresses. A stack can always reach the host's proxy
# on 443, and every route behind it, so this limits what someone who takes
# over Jellyfin can try. Answers to clients pass, and so does everything
# inside the stack.
let
  apply = pkgs.writeShellScript "jellyfin-internet-only" ''
    set -eu
    value=$(${pkgs.coreutils}/bin/cat /run/secrets/JELLYFIN_INTERNET_ONLY 2>/dev/null || true)
    case $value in
      yes) ;;
      "" | no)
        ${pkgs.nftables}/bin/nft -f - <<NFT
    table inet jellyfin_internet_only
    delete table inet jellyfin_internet_only
    NFT
        exit 0
        ;;
      *)
        echo "JELLYFIN_INTERNET_ONLY is '$value'; use yes or no" >&2
        exit 1
        ;;
    esac
    ${pkgs.nftables}/bin/nft -f - <<NFT
    table inet jellyfin_internet_only
    delete table inet jellyfin_internet_only
    table inet jellyfin_internet_only {
      chain output {
        type filter hook output priority filter; policy accept;
        meta skuid "jellyfin" oifname != "lo" ct state new jump private
      }
      chain private {
        ip daddr { 10.0.0.0/8, 100.64.0.0/10, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16 } counter reject
        ip6 daddr { fc00::/7, fe80::/10 } counter reject
      }
    }
    NFT
  '';
in
{
  # Runs again with each start of Jellyfin, so a changed value applies then.
  systemd.services.jellyfin.serviceConfig.ExecStartPre = [ "+${apply}" ];
}
