#!/bin/bash
while true; do
  curl -sf -o /dev/null http://127.0.0.1:8000/ || (cd ~/workspace/pc-thin && setsid python3 serve.py > /tmp/pc-server.log 2>&1 < /dev/null &)
  curl -sf -o /dev/null https://kit.weopen.top/ || (setsid ssh -i /home/hatch/.ssh/id_ed25519 -o UserKnownHostsFile=/home/hatch/.ssh/known_hosts -o ServerAliveInterval=15 -N -R 25851:127.0.0.1:8000 preview@46.8.78.81 > /tmp/preview-tunnel.log 2>&1 < /dev/null &)
  sleep 30
done
