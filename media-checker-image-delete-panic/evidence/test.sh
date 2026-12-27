cd ~/mcp; L=mcp.log; exec >> $L 2>&1
case $1 in
make) for i in 1 2 3; do dd if=/dev/zero of=i$i.img bs=1M count=64 2>/dev/null; mkfs -t bfs -q i$i.img MCP < /dev/null > /dev/null 2>&1; done; mkdir -p /mcpm; sync; echo "made $(ls *.img | wc -l) images, kernel $(md5sum < /boot/system/kernel_x86_64 | cut -c1-8)";;
try) mkdir -p /mcpm; echo "try $2: file devices before: $(ls /dev/disk/virtual/files 2>/dev/null | tr '\n' ' ')"; mount -t bfs ~/mcp/i$2.img /mcpm && echo t > /mcpm/file || { echo "MOUNT FAILED"; exit; }; [ -e /mcpm/file ] && echo "try $2: mounted, deleting the image"; sync; rm ~/mcp/i$2.img; sync; sleep 8; [ -e /mcpm/file ] && echo "try $2: STILL MOUNTED" || echo "try $2: UNMOUNTED, no panic"; sync;;
esac
