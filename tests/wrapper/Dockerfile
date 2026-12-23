# A machine with every project type's services replaced by stand-ins: nothing is downloaded by the role.
ARG UBUNTU=22.04
FROM ubuntu:${UBUNTU}
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends \
      systemd systemd-sysv dbus sudo python3 python3-apt acl unzip zip less cron rsyslog logrotate bsdutils >/dev/null \
 && find /etc/systemd/system /lib/systemd/system -path '*.wants/*' \( -name '*getty*' -o -name '*udev*' -o -name '*resolved*' -o -name '*networkd*' \) -delete
RUN set -e; \
 for s in nginx php8.2-fpm; do printf '[Service]\nExecStart=/bin/sleep infinity\nExecReload=/bin/true\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/$s.service; systemctl enable $s; done; \
 printf '#!/bin/sh\nexec sleep infinity\n' > /usr/bin/java; \
 printf '#!/bin/sh\nid -un\n' > /usr/bin/php; \
 printf '#!/bin/sh\necho a_table\n' > /usr/local/bin/drush; \
 mkdir -p /usr/local/lib/npm/bin; \
 printf '#!/bin/sh\n[ "$1" = start ] && exec sleep infinity\necho "pm2 $1 as $(id -un)"\n' > /usr/local/lib/npm/bin/pm2; \
 chmod 755 /usr/bin/java /usr/bin/php /usr/local/bin/drush /usr/local/lib/npm/bin/pm2; \
 mkdir -p /builds/b && cd /builds/b; \
 mkdir -p web/sites/default bin public var logs wp/uploads up app/bin tomcat/bin tomcat/conf; \
 echo '<?php' > web/sites/default/default.settings.php; echo app > index.html; echo console > bin/console; echo l > logs/keep; echo u > up/keep; \
 printf '#!/bin/sh\nexec sleep infinity\n' > app/bin/app; cp app/bin/app tomcat/bin/catalina.sh; chmod 755 app/bin/app tomcat/bin/catalina.sh; echo x > tomcat/conf/server.xml; \
 zip -qr /builds/app.zip web bin public var logs up index.html; zip -qr /builds/play.zip app; cp /builds/app.zip /builds/app.war; \
 tar czf /builds/tomcat.tar.gz tomcat; echo jar > /builds/app.jar; cd /; rm -rf /builds/b; chmod -R a+rX /builds
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
