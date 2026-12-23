#!/usr/bin/env bash
# Deploys each project type with this role in a throwaway container and checks
# the steamengine script: its owner, its sudo rule and its everyday commands.
# Needs ansible, docker and the community.docker, ansible.posix collections. No
# managed host, no download by the role. Exits 1 if any check failed.
#   IMAGES="22.04" TYPES="nodejs" ./run.sh   one image, one type
#   FROM=/path/to/older/role ./run.sh        install that version first, then upgrade
#   STOP=1 FROM=…                            with the application stopped (needed from 1.5.0 and older:
#                                            the upgrade changes its account, refused while in use)
set -u
cd "$(dirname "$0")"
read -ra IMAGES <<<"${IMAGES:-20.04 22.04}"
read -ra TYPES <<<"${TYPES:-static springboot nodejs play tomcat symfony drupal wordpress}"
ROLE="${ROLE:-$(cd ../.. && pwd)}"; ID="steamengine-$$"; OUT="$(mktemp -d)"
cleanup() { docker ps -aq --filter "label=$ID" | xargs docker rm -f >/dev/null 2>&1; rm -rf "$OUT"; }
trap cleanup EXIT
mkdir -p "$OUT/new" "$OUT/old"; ln -s "$ROLE" "$OUT/new/steamulo.steamengine"
[ -n "${FROM:-}" ] && ln -s "$FROM" "$OUT/old/steamulo.steamengine"
printf '[defaults]\n' > "$OUT/ansible.cfg"
export ANSIBLE_CONFIG="$OUT/ansible.cfg" ANSIBLE_NOCOLOR=1 ANSIBLE_RETRY_FILES_ENABLED=0 ANSIBLE_PYTHON_INTERPRETER=/usr/bin/python3 ANSIBLE_DEPRECATION_WARNINGS=False
for v in "${IMAGES[@]}"; do docker build -q --build-arg "UBUNTU=$v" -t "steamengine-wrapper:$v" . >/dev/null & done; wait

scenario() { # image, type
  local c="$ID-$1-$2" t="$2" n=0
  ok() { echo "ok   $1 $t: $2"; }; ko() { echo "FAIL $1 $t: $2"; }
  local v="$1"
  check() { if eval "$2"; then ok "$v" "$1"; else ko "$v" "$1"; fi; }
  root() { docker exec "$c" bash -c "$1" 2>&1; }
  # shop: the account people and the CI log in with. shopapp: the application itself.
  shop() { docker exec -u shop -w / "$c" timeout 20 bash -c "$1" 2>&1; }
  app() { docker exec -u shopapp -w / "$c" timeout 20 bash -c "$1" 2>&1; }
  play() { ANSIBLE_ROLES_PATH="$OUT/$1" ansible-playbook -i "$c," -c community.docker.docker play.yml -e "type=$t" -e "tomcat_sha=$sha" -e steamengine_tomcat_tomcat_url=file:///builds/tomcat.tar.gz > "$OUT/$c.log" 2>&1; }
  # "log" never ends by itself: ended from outside.
  logs() { shop '~/bin/steamengine log' > "$OUT/$c.tail" & sleep 2; root 'pkill -x tail' >/dev/null; wait $!; cat "$OUT/$c.tail"; }
  changed() { grep -oE 'changed=[0-9]+' "$OUT/$c.log" | tail -1; }
  docker run -d --name "$c" --label "$ID" --privileged --cgroupns=private --tmpfs /run --tmpfs /tmp "steamengine-wrapper:$v" >/dev/null
  for _ in $(seq 60); do root 'systemctl is-active nginx' | grep -qx active && break; sleep 0.5; done
  local sha; sha="$(root 'sha512sum /builds/tomcat.tar.gz' | cut -d' ' -f1)"
  if [ -n "${FROM:-}" ]; then
    play old || { ko "$v" "the older version deploys"; tail -5 "$OUT/$c.log"; return; }
  fi
  [ -n "${STOP:-}" ] && root 'systemctl stop shop shop-worker; pkill -u shopapp; sleep 1' >/dev/null
  play new; check "deploys" '[ $? -eq 0 ]'; grep -A6 'fatal:' "$OUT/$c.log" | head -12
  # wordpress writes its configuration and its backup again on every run.
  local same=changed=0; [ "$t" = wordpress ] && same=changed=2
  play new; check "a second run changes nothing more ($same)" '[ "$(changed)" = "$same" ]'; [ "$(changed)" = "$same" ] || grep -B1 -E '^changed' "$OUT/$c.log" | grep TASK

  local logs=/shop/logs; [ "$t" = symfony ] && logs=/shop/logs/symfony
  local svc=shop S=''; case $t in static) svc=nginx;; symfony|drupal) svc=php8.2-fpm;; wordpress) svc=php8.2-fpm; S=-php;; esac
  check "stop, as the project's account"    'shop "~/bin/steamengine stop$S" >/dev/null; [ "$(root "systemctl is-active $svc")" = inactive ]'
  check "start, as the project's account"   'shop "~/bin/steamengine start$S" >/dev/null; [ "$(root "systemctl is-active $svc")" = active ]'
  check "restart changes the process"       'a="$(root "systemctl show -p MainPID $svc")"; shop "~/bin/steamengine restart$S" >/dev/null; [ "$a" != "$(root "systemctl show -p MainPID $svc")" ]'
  check "status shows the service"          'shop "~/bin/steamengine status$S" | grep -q "Active: active"'
  check "a root command still runs as root" '[ "$(shop "~/bin/steamengine whoami_root")" = root ]'
  check "an app command runs as the app"    '[ "$(shop "~/bin/steamengine whoami_app")" = shopapp ]'
  [[ $t =~ ^(springboot|tomcat|wordpress)$ ]] || check "extra services start and stop"     'shop "~/bin/steamengine worker_stop; ~/bin/steamengine worker_start" >/dev/null; [ "$(root "systemctl is-active shop-worker")" = active ]'
  check "an unknown command is refused"     'shop "~/bin/steamengine nope" | grep -q "Wrong option"'
  check "the cron line runs"                'l="$(root "crontab -u shop -l" | grep "^0 " | cut -d" " -f6-)"; shop "$l"; [ "$(root "tail -1 /shop/logs/cron_tick.log")" = root ]'
  check "the logs are readable"             'shop "echo hello > $logs/a.log"; logs | grep -q hello'

  [ "$t" != nodejs ] || check "pm2 runs as the application" 'shop "~/bin/steamengine status" | grep -q "pm2 show as shopapp"'
  if root 'grep -c "  fixpermissions)" /shop/bin/steamengine' | grep -qx 1; then
    local tree=project_root/www w=project_root/www/up
    case $t in symfony) w=project_root/www/var/cache;; tomcat) tree=project_root/tomcat/webapps/ROOT; w=$tree;; wordpress) tree=project_root/current_release; w=$tree;; esac
    root "mkdir -p /shop/$w && chown shop:shopapp /shop/$w && chmod 770 /shop/$w" >/dev/null
    app "umask 077; echo x > /shop/$w/made_by_app" >/dev/null
    shop '~/bin/steamengine fixpermissions' >/dev/null
    check "fixpermissions gives the app's files back" '[ "$(root "stat -c %U:%G /shop/$w/made_by_app")" = shop:shopapp ]'
    check "fixpermissions sets the modes"   '[ "$(root "stat -c %U:%G:%a /shop/$tree")" = shop:shopapp:750 ]'
    [ "$t" = symfony ] && check "the writable folder stays writable" '[ "$(root "stat -c %a /shop/$w")" = 770 ]'
    if [ "$t" = symfony ] || [ "$t" = drupal ]; then
      app 'umask 077; echo x > /shop/storage/media/m' >/dev/null; shop '~/bin/steamengine fixpermissions' >/dev/null
      check "and in the persistent folders" '[ "$(root "stat -c %U:%a /shop/storage/media/m")" = shop:770 ]'
    fi
    # Hardened machines ask sudo for a terminal, which a deployment has not.
    root "echo 'Defaults requiretty' > /etc/sudoers.d/99-tty; chmod 700 /shop/$tree; /shop/bin/steamengine fixpermissions" >/dev/null
    check "fixpermissions works with sudo's requiretty" '[ "$(root "stat -c %a /shop/$tree")" = 750 ]'
    root 'rm /etc/sudoers.d/99-tty' >/dev/null
  fi
  check "the script and its folder belong to root" '[ "$(root "stat -c %U /opt/steamengine /opt/steamengine/shop /opt/steamengine/shop/steamengine | sort -u")" = root ]'
  check "the usual path is a link to it"    '[ "$(root "readlink /shop/bin/steamengine")" = /opt/steamengine/shop/steamengine ]'
  check "sudo accepts that script alone"    '[ "$(root "cat /etc/sudoers.d/10-shop" | tr -s "\n")" = "shop ALL= NOPASSWD: /opt/steamengine/shop/steamengine *" ]'
  check "the project cannot write to its path" '[ -z "$(root "p=\$(grep -oE \"/[^ ]+steamengine\" /etc/sudoers.d/10-shop); while [ \$p != / ]; do sudo -u shop test -w \$p && echo \$p; p=\$(dirname \$p); done")" ]'
  docker rm -f "$c" >/dev/null
}
run() { scenario "$1" "$2" > "$OUT/$1-$2.res" 2>&1; }
for v in "${IMAGES[@]}"; do for t in "${TYPES[@]}"; do
  while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-6}" ]; do sleep 0.3; done; run "$v" "$t" &
done; done; wait
cat "$OUT"/*.res
echo "$(cat "$OUT"/*.res | grep -c '^ok ') passed, $(cat "$OUT"/*.res | grep -c '^FAIL ') failed"
! grep -q '^FAIL ' "$OUT"/*.res
