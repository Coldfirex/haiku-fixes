# Seed files for fuzzpkg: small packages (uncompressed and compressed) and
# a repository file, made with the package tools.
set -e
cd ~/fuzzpkg
rm -rf seeds work && mkdir -p seeds work/content
cd work/content
mkdir -p bin lib/sub data/deskbar/menu settings
printf '#!/bin/sh\necho hello\n' > bin/hello; chmod 755 bin/hello
head -c 70000 /boot/system/lib/libroot.so > lib/libdata.so
printf 'short\n' > data/a.txt
head -c 3000 /dev/urandom > lib/sub/random.bin
ln -s ../bin/hello data/deskbar/menu/hello
ln -s /boot/system/apps data/abs-link
printf 'x=1\n' > settings/hello.conf
addattr -t mime BEOS:TYPE text/plain data/a.txt
addattr -t int32 count 42 data/a.txt
addattr -t string comment "a longer attribute value for the fuzzer" bin/hello
cat > ../PackageInfo <<'P'
name			fuzzseed
version			1.2.3~beta4-5
architecture	x86_64
summary			"A package for the fuzzer"
description		"Every kind of package info attribute, with files, links and
attributes."
packager		"Nobody <nobody@example.com>"
vendor			"Fuzz Vendor"
copyrights		{ "2026 Someone" "2026 Someone Else" }
licenses		{ "MIT" "GNU GPL v2" }
flags			{ approve_license system_package }
urls			{ "https://example.com/" }
source-urls		{ "https://example.com/src.tar.gz" }
provides {
	fuzzseed = 1.2.3~beta4-5 compat >= 1.0
	cmd:hello = 1.2.3
	lib:libdata = 1.0
}
requires {
	haiku >= r1~beta4
	lib:libroot
	cmd:sh
}
supplements { haiku }
conflicts { oldfuzz < 1.0 }
freshens { fuzzseed < 1.0 }
replaces { oldfuzz }
global-writable-files {
	"settings/hello.conf" keep-old
	"settings/somedir" directory auto-merge
}
user-settings-files {
	"settings/user.conf" template "settings/hello.conf"
	"settings/userdir" directory
}
users {
	fuzzuser real-name "Fuzz User" home "/boot/home/fuzz" shell "/bin/sh" groups fuzzgroup
}
groups { fuzzgroup }
post-install-scripts { "bin/hello" }
pre-uninstall-scripts { "bin/hello" }
P
cp ../PackageInfo .PackageInfo
package create -q -0 ../../seeds/fuzzseed-0.hpkg
package create -q -9 ../../seeds/fuzzseed-9.hpkg
package create -q -1 ../../seeds/fuzzseed-1.hpkg
cd ..
# a minimal package: only the info
mkdir -p empty && cd empty
sed -e 's/^name.*/name			tiny/' -e '/^provides/,/^}/c provides { tiny = 1 }' ../PackageInfo > ../TinyInfo
cp ../TinyInfo .PackageInfo
package create -q -0 ../../seeds/tiny-0.hpkg
cd ..
cat > repo.info <<'R'
name		FuzzRepo
vendor		"Fuzz Vendor"
summary		"A repository for the fuzzer"
priority	1
baseurl		https://example.com/repo
identifier	tag:example.com,2026:fuzz
architecture x86_64
R
package_repo create -q repo.info ../seeds/fuzzseed-0.hpkg ../seeds/tiny-0.hpkg
mv repo ../seeds/fuzzrepo.hpkr
cd ..
cp /boot/system/packages/netcat-1.10-4-x86_64.hpkg seeds/
ls -la seeds
for f in seeds/*.hpkg; do package list -i $f > /dev/null 2>&1 && echo "ok $f" || echo "BAD $f"; done
package_repo list seeds/fuzzrepo.hpkr > /dev/null 2>&1 && echo "ok repo" || echo "BAD repo"
