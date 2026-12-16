#!/usr/bin/env bash
set -euo pipefail

SITE_PORT="${SITE_PORT:-8080}"
SITE_DOMAIN="${SITE_DOMAIN:-_}"
SITE_DIR="/var/www/myscript-blog"
NGINX_CONF="/etc/nginx/conf.d/myscript-blog.conf"

if [[ "${EUID}" -ne 0 ]]; then
  echo "请使用 sudo 运行此脚本，例如：sudo bash deploy-blog.sh" >&2
  exit 1
fi

if [[ -t 1 || -t 2 ]]; then
  DOMAIN_DEFAULT=""
  if [[ "$SITE_DOMAIN" != "_" ]]; then
    DOMAIN_DEFAULT="$SITE_DOMAIN"
  fi
  read -r -p "绑定域名（留空表示通过 VPS 公网 IP 访问） [${DOMAIN_DEFAULT}]: " DOMAIN_INPUT </dev/tty
  if [[ -n "$DOMAIN_INPUT" ]]; then
    SITE_DOMAIN="$DOMAIN_INPUT"
  elif [[ -z "$DOMAIN_DEFAULT" ]]; then
    SITE_DOMAIN="_"
  fi

  read -r -p "网站端口 [${SITE_PORT}]: " PORT_INPUT </dev/tty
  if [[ -n "$PORT_INPUT" ]]; then
    SITE_PORT="$PORT_INPUT"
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

if [[ "$SITE_DOMAIN" != "_" ]] &&
  { (( ${#SITE_DOMAIN} > 253 )) ||
    ! [[ "$SITE_DOMAIN" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)*[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]]; }; then
  echo "SITE_DOMAIN 必须是有效的主机名（例如 blog.example.com），或使用 _ 匹配所有主机名。" >&2
  exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
  echo "此脚本目前仅支持使用 apt-get 的 Ubuntu/Debian 系统。" >&2
  exit 1
fi

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y nginx

install -d -o root -g root -m 0755 "$SITE_DIR"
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

nginx -t
if systemctl is-active --quiet nginx; then
  systemctl reload nginx
else
  systemctl enable --now nginx
fi

echo "博客已部署到 ${SITE_DIR}。"
if [[ "$SITE_DOMAIN" == "_" ]]; then
  echo "访问地址：http://<VPS公网IP>:${SITE_PORT}"
else
  echo "访问地址：http://${SITE_DOMAIN}:${SITE_PORT}"
fi
echo "如无法访问，请确认 VPS 防火墙和云平台安全组已放行 TCP ${SITE_PORT}。"
