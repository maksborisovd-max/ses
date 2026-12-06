#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo 'Запустите через sudo'; exit 1; }
[[ -f ${1:-} ]] || { echo 'Использование: sudo bash setup.sh /путь/к/ключу.pub'; exit 1; }
key=$(cat "$1"); [[ $key =~ ^ssh-ed25519\ [A-Za-z0-9+/=]+(\ .*)?$ ]] || { echo 'Нужен публичный ключ ed25519'; exit 1; }
# Do not replace an existing virtual host.
conf=/etc/nginx/sites-available/osc45.conf
if [[ -e $conf ]] && ! grep -q '^# OSC45 managed site$' "$conf"; then echo 'Конфигурация уже существует; проверьте вручную'; exit 1; fi
apt-get update
apt-get install -y nginx php8.3-fpm php8.3-cli certbot python3-certbot-nginx openssh-server ca-certificates
id oscdeploy >/dev/null 2>&1 || useradd -m -s /bin/bash oscdeploy
install -d -o oscdeploy -g oscdeploy -m 700 /home/oscdeploy/.ssh
touch /home/oscdeploy/.ssh/authorized_keys
if ! grep -Fxq "restrict $key" /home/oscdeploy/.ssh/authorized_keys; then printf 'restrict %s\n' "$key" >> /home/oscdeploy/.ssh/authorized_keys; fi
chown oscdeploy:oscdeploy /home/oscdeploy/.ssh/authorized_keys; chmod 600 /home/oscdeploy/.ssh/authorized_keys
install -d -o oscdeploy -g oscdeploy -m 755 /var/www/osc45 /var/www/osc45/releases
install -d -o www-data -g www-data -m 750 /var/lib/osc45
install -d -o www-data -g www-data -m 755 /var/lib/osc45/uploads
if [[ ! -f /var/lib/osc45/admin.hash ]]; then
  read -rsp 'Задайте пароль админ-панели (минимум 14 символов): ' pass; echo
  [[ ${#pass} -ge 14 ]] || { echo 'Слишком короткий пароль'; exit 1; }
  printf '%s' "$pass" | php -r 'echo password_hash(stream_get_contents(STDIN), PASSWORD_DEFAULT), PHP_EOL;' > /var/lib/osc45/admin.hash
  unset pass; chown root:www-data /var/lib/osc45/admin.hash; chmod 640 /var/lib/osc45/admin.hash
fi
cat >/etc/php/8.3/fpm/conf.d/99-osc45.ini <<'INI'
upload_max_filesize=10M
post_max_size=12M
max_input_vars=2000
max_execution_time=60
expose_php=Off
INI
# Only dedicated site; keep other Nginx hosts untouched. Preserve Certbot changes on reruns.
if [[ ! -f $conf ]]; then
cat > "$conf" <<'NGINX'
# OSC45 managed site
server {
    listen 80;
    server_name osc45.ru;
    root /var/www/osc45/current/public;
    index index.php;
    client_max_body_size 12m;
    add_header X-Content-Type-Options nosniff always;
    add_header Referrer-Policy strict-origin-when-cross-origin always;
    location / { try_files $uri $uri/ =404; }
    location /assets/ { try_files $uri =404; expires 7d; }
    location ~ ^/uploads/([a-f0-9]{32}\.(?:jpg|png|webp))$ {
        alias /var/lib/osc45/uploads/$1;
        expires 7d;
        add_header X-Content-Type-Options nosniff always;
    }
    location ~ ^/(?:index|admin)\.php$ {
        try_files $uri =404;
        include fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $realpath_root$fastcgi_script_name;
        fastcgi_param HTTPS $https if_not_empty;
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
    }
    location ~ \.php { return 404; }
    location ~ /\. { deny all; }
}
NGINX
fi
ln -sfn "$conf" /etc/nginx/sites-enabled/osc45.conf
nginx -t
systemctl enable --now nginx php8.3-fpm ssh
systemctl restart php8.3-fpm
systemctl reload nginx
# Verify this fingerprint independently before trusting ssh-keyscan.
echo 'Строка для GitHub secret SSH_KNOWN_HOSTS:'
printf '79.132.143.113 '; cat /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $1, $2}'
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
printf '\nГотово. После первого деплоя и проверки DNS выполните:\n  sudo certbot --nginx -d osc45.ru --redirect\n'
