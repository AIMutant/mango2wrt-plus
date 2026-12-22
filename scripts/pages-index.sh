#!/bin/sh
# Writes index.html of the package feed on GitHub Pages (branch gh-pages): the start page of
# https://aimutant.github.io/travelwrt/. The branch has .nojekyll, so a Markdown page would not be
# turned into HTML and the address would answer 404.
# usage: scripts/pages-index.sh DIR   (a checkout of gh-pages)
set -eu
d=${1:?usage: pages-index.sh DIR}
rm -f "$d/index.md"
{
	cat <<'H'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>TravelWrt package feed</title>
<style>body{font-family:system-ui,sans-serif;max-width:46rem;margin:2rem auto;padding:0 1rem;line-height:1.5}code,pre{background:#f2f2f2;padding:.1rem .3rem}pre{padding:.6rem;overflow-x:auto}</style>
</head>
<body>
<h1>TravelWrt package feed</h1>
<p>The apk packages of <a href="https://github.com/AIMutant/travelwrt">TravelWrt</a>, a travel-router interface for OpenWrt 25.12. Images for the GL.iNet GL-MG1300 (Mango 2) are in the <a href="https://github.com/AIMutant/openwrt-mango2/releases">releases of openwrt-mango2</a>.</p>
<h2>Install</h2>
<p>On a router with OpenWrt 25.12, over SSH:</p>
<pre>wget -O /tmp/install.sh https://aimutant.github.io/travelwrt/install.sh &amp;&amp; sh /tmp/install.sh</pre>
<p>Details: <a href="https://github.com/AIMutant/travelwrt/blob/main/docs/03-flash.md#way-a-the-installer">the installer</a>.</p>
<h2>Feeds</h2>
<ul>
H
	for f in "$d"/*/packages.adb; do
		[ -f "$f" ] || continue
		s=${f%/packages.adb}; s=${s##*/}
		case $s in *-rc) what="OpenWrt ${s%-rc}, release candidates of TravelWrt" ;; *) what="OpenWrt $s" ;; esac
		printf '<li>%s: <a href="%s/packages.adb"><code>%s/packages.adb</code></a></li>\n' "$what" "$s" "$s"
	done
	cat <<'H'
</ul>
<p>Signing key: <a href="mango2wrt-plus.pem"><code>mango2wrt-plus.pem</code></a> (the project's earlier name, kept so existing routers keep updating).</p>
</body>
</html>
H
} > "$d/index.html"
