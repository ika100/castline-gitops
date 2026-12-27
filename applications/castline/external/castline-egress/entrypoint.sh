# castline-egress entrypoint (run by /bin/sh -c; also used by tests/egress/test-proxy.sh). Starts Squid in the mode of
# the ConfigMap key `mode`; any other value refuses to start, so a typo never opens the proxy.
case "$CASTLINE_EGRESS_MODE" in
  enforce|log-only)
    exec /usr/sbin/squid-gnutls -N -f "/etc/castline-egress/squid/$CASTLINE_EGRESS_MODE.conf" ;;
  *)
    echo "castline-egress: mode '$CASTLINE_EGRESS_MODE' is neither enforce nor log-only; refusing to start" >&2
    exit 1 ;;
esac
