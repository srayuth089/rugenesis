#!/usr/bin/env bash
set -euo pipefail
base=$1 web=$2
source "$(dirname "$0")/connect.bash"
groupadd --system rt-common
useradd --system --no-create-home --gid rt-common --shell /usr/sbin/nologin rt-daemon
useradd --create-home --shell /usr/sbin/nologin --groups rt-common rt-user
usermod -aG rt-common www-data
install -d -o rt-daemon -g rt-common -m 2770 "$base" "$base"/{download,.session,log,watch/load,watch/start}
ln -s "$base" /home/rt-user/rtorrent
cat > "$base/.rtorrent.rc" <<RC
method.insert = cfg.basedir, private|const|string, (cat,"$base/")
method.insert = cfg.download, private|const|string, (cat,(cfg.basedir),"download/")
method.insert = cfg.session, private|const|string, (cat,(cfg.basedir),".session/")
method.insert = cfg.logs, private|const|string, (cat,(cfg.basedir),"log/")
method.insert = cfg.watch, private|const|string, (cat,(cfg.basedir),"watch/")
method.insert = socket.path, private|const|string, (cat,"/run/rtorrent/")
system.daemon.set = true
system.umask.set = 0007
session.umask.set = 0027
session.path.set = (cfg.session)
directory.default.set = (cfg.download)
network.listen.port.range.set = 50000-50000
network.listen.port.random.set = no
network.scgi.open_local = $socket
execute.nothrow = chmod,770,(cat,(socket.path),rpc.socket)
network.xmlrpc.size_limit.set = 4M
dht.mode.set = disable
protocol.pex.set = no
trackers.delay_scrape = yes
log.open_file = "log", (cat,(cfg.logs),"rtorrent-",(system.time),".log")
log.add_output = "errors", "log"
schedule = watch_load, 11, 10, ((load.verbose, (cat, (cfg.watch), "load/*.torrent")))
schedule = watch_start, 10, 10, ((load.start_verbose, (cat, (cfg.watch), "start/*.torrent")))
RC
chown rt-daemon:rt-common "$base/.rtorrent.rc"
chmod 640 "$base/.rtorrent.rc"
cat >/etc/systemd/system/rtorrent.service <<UNIT
[Unit]
Description=rTorrent daemon
After=network.target
RequiresMountsFor=$base

[Service]
User=rt-daemon
Group=rt-common
RuntimeDirectory=rtorrent
RuntimeDirectoryMode=0770
ExecStart=/usr/bin/rtorrent -n -o import=$base/.rtorrent.rc
KillSignal=SIGINT
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT
sed -i '/localHostedMode/ s/false/true/; /log_file/ s#/tmp/errors.log#/var/log/rutorrent/errors.log#' app/conf/config.php
configure_rpc app/conf/config.php
printf '\n[rpc]\nenabled = no\n' >> app/conf/plugins.ini
install -d -o www-data -g www-data -m 750 /var/log/rutorrent
chown -R root:root app
mkdir -p app/share app/conf/users
chown -R www-data:www-data app/share app/conf/users
mv app "$web"
site=${web##*/}
cat >"/etc/apache2/sites-available/$site.conf" <<CONF
<VirtualHost *:80>
    DocumentRoot $web
    <Directory "$web">
        Options -Indexes
        AllowOverride None
        # ruGenesis access begin
        Require local
        # ruGenesis access end
    </Directory>
    <DirectoryMatch "^$web/(conf|share)(/|$)">
        Require all denied
    </DirectoryMatch>
    ErrorLog \${APACHE_LOG_DIR}/rutorrent_error.log
    CustomLog \${APACHE_LOG_DIR}/rutorrent.log combined
</VirtualHost>
CONF
a2dissite 000-default
a2ensite "$site"
apache2ctl configtest
