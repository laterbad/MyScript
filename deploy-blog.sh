#!/usr/bin/env bash
set -euo pipefail

SITE_DIR="/var/www/myscript-blog"
NGINX_CONF="/etc/nginx/conf.d/myscript-blog.conf"
CONFIG_FILE="/etc/myscript-blog.conf"
ACME_WEBROOT="/var/www/letsencrypt"
CERT_NAME="myscript-blog"
RENEWAL_HOOK="/etc/letsencrypt/renewal-hooks/deploy/myscript-blog-reload-nginx"

if [[ "${EUID}" -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本，例如：sudo bash deploy-blog.sh" >&2
  exit 1
fi

ENV_SITE_DOMAIN="${SITE_DOMAIN-}"
ENV_SITE_PORT="${SITE_PORT-}"
ENV_ENABLE_HTTPS="${ENABLE_HTTPS-}"
SITE_DOMAIN="_"
SITE_PORT=""
ENABLE_HTTPS="yes"

if [[ -r "$CONFIG_FILE" ]]; then
  while IFS='=' read -r key value; do
    case "$key" in
      SITE_DOMAIN) SITE_DOMAIN="$value" ;;
      SITE_PORT) SITE_PORT="$value" ;;
      ENABLE_HTTPS) ENABLE_HTTPS="$value" ;;
    esac
  done < "$CONFIG_FILE"
fi

[[ -n "$ENV_SITE_DOMAIN" ]] && SITE_DOMAIN="$ENV_SITE_DOMAIN"
[[ -n "$ENV_SITE_PORT" ]] && SITE_PORT="$ENV_SITE_PORT"
[[ -n "$ENV_ENABLE_HTTPS" ]] && ENABLE_HTTPS="$ENV_ENABLE_HTTPS"

if [[ -t 1 || -t 2 ]]; then
  DOMAIN_DEFAULT="$SITE_DOMAIN"
  [[ "$SITE_DOMAIN" == "_" ]] && DOMAIN_DEFAULT="无"
  read -e -r -p "请输入域名（例如 blog.example.com；留空保留当前值，输入 - 清除） [${DOMAIN_DEFAULT}]: " DOMAIN_INPUT </dev/tty
  if [[ "$DOMAIN_INPUT" == "-" ]]; then
    SITE_DOMAIN="_"
  elif [[ -n "$DOMAIN_INPUT" ]]; then
    SITE_DOMAIN="$DOMAIN_INPUT"
  fi

  HTTPS_DEFAULT="$ENABLE_HTTPS"
  while true; do
    read -e -r -p "自动申请 HTTPS 证书？输入 y=是，n=否；回车保持当前设置 [${HTTPS_DEFAULT}]: " HTTPS_INPUT </dev/tty
    case "${HTTPS_INPUT,,}" in
      "") break ;;
      y|yes) ENABLE_HTTPS="yes"; break ;;
      n|no) ENABLE_HTTPS="no"; break ;;
      *) echo "请输入 y 或 n。" >&2 ;;
    esac
  done

  if [[ -z "$SITE_PORT" ]]; then
    if [[ "$ENABLE_HTTPS" == "yes" ]]; then
      SITE_PORT="443"
    else
      SITE_PORT="80"
    fi
  fi

  read -e -r -p "网站端口 [${SITE_PORT}]: " PORT_INPUT </dev/tty
  if [[ -n "$PORT_INPUT" ]]; then
    SITE_PORT="$PORT_INPUT"
  fi
fi

if [[ -z "$SITE_PORT" ]]; then
  if [[ "$ENABLE_HTTPS" == "yes" ]]; then
    SITE_PORT="443"
  else
    SITE_PORT="80"
  fi
fi

if ! [[ "$SITE_PORT" =~ ^[0-9]{1,5}$ ]]; then
  echo "SITE_PORT 必须是 1 到 65535 之间的端口号。" >&2
  exit 1
fi
SITE_PORT=$((10#$SITE_PORT))
if (( SITE_PORT < 1 || SITE_PORT > 65535 )); then
  echo "SITE_PORT 必须是 1 到 65535 之间的端口号。" >&2
  exit 1
fi

if [[ "$ENABLE_HTTPS" != "yes" && "$ENABLE_HTTPS" != "no" ]]; then
  echo "ENABLE_HTTPS 必须是 yes 或 no。" >&2
  exit 1
fi

if [[ "$SITE_DOMAIN" != "_" ]] &&
  { (( ${#SITE_DOMAIN} > 253 )) ||
    ! [[ "$SITE_DOMAIN" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)*[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]]; }; then
  echo "SITE_DOMAIN 必须是有效的主机名（例如 blog.example.com），或使用 _ 匹配所有主机名。" >&2
  exit 1
fi

if ! command -v ss >/dev/null 2>&1; then
  echo "端口占用检查需要 ss 命令，请先安装 iproute2（apt-get install iproute2）后重试。" >&2
  exit 1
fi

NGINX_ACTIVE="no"
if systemctl is-active --quiet nginx; then
  NGINX_ACTIVE="yes"
fi

port_is_available() {
  local port="$1"
  local listeners
  local listener

  if ! listeners="$(ss -H -ltnp "sport = :${port}")"; then
    echo "无法检查 TCP 端口 ${port} 的占用情况。" >&2
    return 2
  fi

  [[ -z "$listeners" ]] && return 0

  while IFS= read -r listener; do
    if [[ "$NGINX_ACTIVE" == "yes" && "$listener" == *'"nginx"'* ]]; then
      continue
    fi
    return 1
  done <<< "$listeners"

  return 0
}

select_site_port() {
  local requested="$SITE_PORT"
  local candidate status
  local -a candidates

  if [[ "$ENABLE_HTTPS" == "yes" ]]; then
    case "$requested" in
      443) candidates=(443 8443 9443) ;;
      8443) candidates=(8443 9443) ;;
      9443) candidates=(9443) ;;
      *) candidates=("$requested" 443 8443 9443) ;;
    esac
  else
    case "$requested" in
      80) candidates=(80 8080 8081) ;;
      8080) candidates=(8080 8081) ;;
      8081) candidates=(8081) ;;
      *) candidates=("$requested" 80 8080 8081) ;;
    esac
  fi

  for candidate in "${candidates[@]}"; do
    if port_is_available "$candidate"; then
      SITE_PORT="$candidate"
      if [[ "$SITE_PORT" != "$requested" ]]; then
        echo "端口 ${requested} 已被占用，自动改用端口 ${SITE_PORT}。" >&2
      fi
      return 0
    else
      status=$?
      if (( status != 1 )); then
        return "$status"
      fi
    fi
  done

  echo "端口 ${requested} 及同系列备用端口均被占用，请释放端口后重试。" >&2
  return 1
}

if [[ "$ENABLE_HTTPS" == "yes" ]]; then
  if [[ "$SITE_DOMAIN" == "_" ]]; then
    echo "自动配置 HTTPS 需要绑定一个真实域名。" >&2
    exit 1
  fi
  if (( SITE_PORT == 80 )); then
    echo "启用 HTTPS 时，网站端口不能使用 80；80 端口用于证书验证和 HTTP 跳转。" >&2
    exit 1
  fi
fi

if [[ "$ENABLE_HTTPS" == "yes" ]]; then
  if port_is_available 80; then
    :
  else
    PORT_STATUS=$?
    if (( PORT_STATUS == 1 )); then
      echo "启用 HTTPS 需要 TCP 80 用于 Let's Encrypt 验证；该端口已被占用，无法自动换端口。请释放 TCP 80 后重试。" >&2
      exit 1
    fi
    exit "$PORT_STATUS"
  fi
fi

if ! select_site_port; then
  exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "此脚本目前仅支持使用 apt-get 的 Ubuntu/Debian 系统。" >&2
  exit 1
fi

apt-get update
if [[ "$ENABLE_HTTPS" == "yes" ]]; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y nginx certbot
else
  DEBIAN_FRONTEND=noninteractive apt-get install -y nginx
fi

install -d -o root -g root -m 0755 "$SITE_DIR"
if [[ ! -f "$SITE_DIR/index.html" ]]; then
cat > "$SITE_DIR/index.html" <<'HTML'
<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="description" content="一个部署在 VPS 上的简单博客">
  <title>我的博客</title>
  <link rel="stylesheet" href="/style.css">
</head>
<body>
  <header class="site-header">
    <a class="brand" href="/">我的博客</a>
    <span>记录想法，分享生活</span>
  </header>
  <main>
    <section class="intro">
      <p class="eyebrow">欢迎来到</p>
      <h1>我的博客</h1>
      <p>这是一个运行在 VPS 上的简单静态博客。你可以编辑这个页面，发布自己的文章。</p>
    </section>
    <section aria-labelledby="latest-title">
      <h2 id="latest-title">最新文章</h2>
      <article class="post">
        <p class="date">2026 年 12 月 16 日</p>
        <h3>博客已经上线</h3>
        <p>部署成功！修改 <code>/var/www/myscript-blog/index.html</code> 来更新博客内容。</p>
      </article>
      <article class="post">
        <p class="date">开始写作</p>
        <h3>这里是你的新起点</h3>
        <p>你可以将文章写成 HTML，或者后续接入静态站点生成器来管理更多内容。</p>
      </article>
    </section>
  </main>
  <footer>由我的 VPS 提供服务</footer>
</body>
</html>
HTML
fi

if [[ ! -f "$SITE_DIR/style.css" ]]; then
cat > "$SITE_DIR/style.css" <<'CSS'
:root {
  color-scheme: light;
  font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
  color: #233044;
  background: #f5f7fb;
}

* { box-sizing: border-box; }

body {
  margin: 0;
  line-height: 1.7;
}

.site-header, main, footer {
  width: min(100% - 2rem, 760px);
  margin-inline: auto;
}

.site-header {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding-block: 1.25rem;
  color: #64748b;
  font-size: .9rem;
}

.brand {
  color: #233044;
  font-size: 1.1rem;
  font-weight: 700;
  text-decoration: none;
}

main { padding-block: 3rem 5rem; }

.intro {
  padding: 2rem;
  margin-bottom: 3rem;
  border-radius: 1rem;
  background: #e8efff;
}

.eyebrow, .date {
  color: #64748b;
  font-size: .85rem;
}

h1 { margin: 0; font-size: clamp(2rem, 7vw, 3.25rem); }
h2 { margin-bottom: 1rem; }

.post {
  padding: 1.25rem 1.5rem;
  margin-block: 1rem;
  border: 1px solid #e2e8f0;
  border-radius: .75rem;
  background: white;
}

.post h3 { margin: .25rem 0; }
.post p { margin-block: .5rem; }
.post .date { margin-top: 0; }

footer {
  padding-block: 1.5rem;
  border-top: 1px solid #e2e8f0;
  color: #64748b;
  text-align: center;
}
CSS
fi

write_http_only_config() {
  cat > "$NGINX_CONF" <<NGINX
server {
    listen ${SITE_PORT};
    listen [::]:${SITE_PORT};
    server_name ${SITE_DOMAIN};
    root ${SITE_DIR};
    index index.html;

    location / {
        try_files \$uri \$uri/ =404;
    }

    location ~* \.(css|html)$ {
        add_header Cache-Control "no-cache";
    }
}
NGINX
}

write_acme_bootstrap_config() {
  install -d -o root -g root -m 0755 "$ACME_WEBROOT"
  cat > "$NGINX_CONF" <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name ${SITE_DOMAIN};

    location ^~ /.well-known/acme-challenge/ {
        root ${ACME_WEBROOT};
        default_type "text/plain";
        try_files \$uri =404;
    }

    location / {
        return 404;
    }
}

server {
    listen ${SITE_PORT};
    listen [::]:${SITE_PORT};
    server_name ${SITE_DOMAIN};
    root ${SITE_DIR};
    index index.html;

    location / {
        try_files \$uri \$uri/ =404;
    }
}
NGINX
}

write_https_config() {
  HTTPS_URL="https://${SITE_DOMAIN}"
  if (( SITE_PORT != 443 )); then
    HTTPS_URL+=":${SITE_PORT}"
  fi

  cat > "$NGINX_CONF" <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name ${SITE_DOMAIN};

    location ^~ /.well-known/acme-challenge/ {
        root ${ACME_WEBROOT};
        default_type "text/plain";
        try_files \$uri =404;
    }

    location / {
        return 301 ${HTTPS_URL}\$request_uri;
    }
}

server {
    listen ${SITE_PORT} ssl;
    listen [::]:${SITE_PORT} ssl;
    server_name ${SITE_DOMAIN};
    root ${SITE_DIR};
    index index.html;

    ssl_certificate /etc/letsencrypt/live/${CERT_NAME}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${CERT_NAME}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;

    location / {
        try_files \$uri \$uri/ =404;
    }

    location ~* \.(css|html)$ {
        add_header Cache-Control "no-cache";
    }
}
NGINX
}

start_or_reload_nginx() {
  nginx -t
  if systemctl is-active --quiet nginx; then
    systemctl reload nginx
  else
    systemctl enable --now nginx
  fi
}

if [[ "$ENABLE_HTTPS" == "yes" ]]; then
  write_acme_bootstrap_config
  start_or_reload_nginx

  if ! certbot certonly \
    --webroot --webroot-path "$ACME_WEBROOT" \
    --cert-name "$CERT_NAME" \
    --domain "$SITE_DOMAIN" \
    --register-unsafely-without-email \
    --agree-tos --non-interactive --keep-until-expiring; then
    write_http_only_config
    start_or_reload_nginx
    echo "证书签发失败；已恢复 HTTP 配置。请确认域名解析正确且 TCP 80 可从公网访问，然后重试。" >&2
    exit 1
  fi

  install -d -o root -g root -m 0755 "$(dirname "$RENEWAL_HOOK")"
  cat > "$RENEWAL_HOOK" <<'HOOK'
#!/bin/sh
systemctl reload nginx
HOOK
  chmod 0755 "$RENEWAL_HOOK"
  systemctl enable --now certbot.timer
  write_https_config
else
  write_http_only_config
fi

start_or_reload_nginx

umask 077
cat > "$CONFIG_FILE" <<CONFIG
SITE_DOMAIN=${SITE_DOMAIN}
SITE_PORT=${SITE_PORT}
ENABLE_HTTPS=${ENABLE_HTTPS}
CONFIG
chmod 0600 "$CONFIG_FILE"

echo "博客已部署到 ${SITE_DIR}。"
if [[ "$ENABLE_HTTPS" == "yes" ]]; then
  HTTPS_URL="https://${SITE_DOMAIN}"
  if (( SITE_PORT != 443 )); then
    HTTPS_URL+=":${SITE_PORT}"
  fi
  echo "访问地址：${HTTPS_URL}"
  echo "HTTP 请求将从端口 80 跳转到 HTTPS。证书到期后由 certbot.timer 自动续期。"
  echo "未注册联系邮箱，不会收到证书到期或账户通知。"
  echo "请在 VPS 防火墙和云平台安全组中放行 TCP 80 和 ${SITE_PORT}。"
elif [[ "$SITE_DOMAIN" == "_" ]]; then
  if (( SITE_PORT == 80 )); then
    echo "访问地址：http://<VPS公网IP>"
  else
    echo "访问地址：http://<VPS公网IP>:${SITE_PORT}"
  fi
  echo "请在 VPS 防火墙和云平台安全组中放行 TCP ${SITE_PORT}。"
else
  if (( SITE_PORT == 80 )); then
    echo "访问地址：http://${SITE_DOMAIN}"
  else
    echo "访问地址：http://${SITE_DOMAIN}:${SITE_PORT}"
  fi
  echo "请在 VPS 防火墙和云平台安全组中放行 TCP ${SITE_PORT}。"
fi
