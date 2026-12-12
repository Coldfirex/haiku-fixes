param([int]$Seconds = 4, [int]$Pps = 0, [int]$IfIndex = 13)
# IPv6 multicast flood from this PC to ff12::1:3 and ff12::1:4 port 7788, out interface IfIndex (link scope).
$u = New-Object System.Net.Sockets.UdpClient ([System.Net.Sockets.AddressFamily]::InterNetworkV6)
$u.Client.SetSocketOption([System.Net.Sockets.SocketOptionLevel]::IPv6, [System.Net.Sockets.SocketOptionName]::MulticastInterface, $IfIndex)
$u.Client.SetSocketOption([System.Net.Sockets.SocketOptionLevel]::IPv6, [System.Net.Sockets.SocketOptionName]::MulticastTimeToLive, 1)
$a = New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Parse("ff12::1:3")), 7788
$b = New-Object System.Net.IPEndPoint ([System.Net.IPAddress]::Parse("ff12::1:4")), 7788
$d = [System.Text.Encoding]::ASCII.GetBytes("flood6")
$sw = [Diagnostics.Stopwatch]::StartNew(); $n = 0; $err = 0
while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
	try { if ($n % 2) { [void]$u.Send($d, $d.Length, $a) } else { [void]$u.Send($d, $d.Length, $b) } } catch { $err++ }
	$n++
	if ($Pps -gt 0 -and ($n % 20) -eq 0) { while ($n -gt $Pps * $sw.Elapsed.TotalSeconds) { Start-Sleep -Milliseconds 2 } }
}
"sent $n errors $err"
