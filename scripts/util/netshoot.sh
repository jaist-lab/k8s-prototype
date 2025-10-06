#!/bin/bash

# 未設定ならばdlcsv1に接続
nodename=${1:-dlcsv1}

echo "kubernetes run for $nodename"
echo "  include: curl, wget, dig, ping, traceroute, tcpdump, nmap, iperf3, netcat, ssh, telnet, jq, httpie ..."

# netshootで起動する
kubectl run test-terminal --image=nicolaka/netshoot --rm -it \
  --overrides="{\"spec\":{\"nodeName\":\"$nodename\",\"tolerations\":[{\"key\":\"dedicated\",\"operator\":\"Equal\",\"value\":\"gpu-compute\",\"effect\":\"NoSchedule\"}]}}" \
  -- bash

