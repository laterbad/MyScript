# MyScript

## 在 VPS 上部署简单博客

`deploy-blog.sh` 会在 Ubuntu/Debian VPS 上安装 Nginx，并部署一个无需数据库的静态博客。它也可以通过 Let's Encrypt 自动申请 HTTPS 证书，并设置证书自动续期。

### 无需克隆仓库（推荐）

在 VPS 的交互式终端运行下面的命令，按提示输入域名并选择是否启用 HTTPS。新安装默认启用 HTTPS；直接按回车会沿用已有设置，首次运行则默认启用 HTTPS。启用 HTTPS 时默认使用 443 端口，可直接通过 `https://你的域名` 访问；不启用 HTTPS 时默认使用 80 端口，可通过 `http://你的域名` 访问。端口被占用时，HTTPS 网站端口按 443、8443、9443 顺序，HTTP 网站端口按 80、8080、8081 顺序选择首个空闲端口。HTTPS 必须使用 TCP 80 进行 Let's Encrypt 验证，因此 TCP 80 被占用时会报错，不会尝试其他端口。脚本不登记 Let's Encrypt 联系邮箱，因此不会收到证书到期或账户通知。

```bash
curl -fsSL https://raw.githubusercontent.com/laterbad/MyScript/main/deploy-blog.sh | sudo bash
```

启用 HTTPS 前，先将域名 DNS 的 A 记录（以及可选的 AAAA 记录）指向 VPS，并确保公网可以访问 TCP 80 和 443。端口 80 用于证书签发和 HTTP 跳转，HTTPS 使用标准端口 443；Let's Encrypt 会自动续期证书。若手动选择非标准端口（例如 8443），访问时需要在域名后加端口。HTTP 模式默认使用标准端口 80。

### 下载后运行

如果希望先查看脚本再运行，可直接下载单个脚本文件，不需要克隆仓库：

```bash
curl -fsSLo deploy-blog.sh https://raw.githubusercontent.com/laterbad/MyScript/main/deploy-blog.sh
less deploy-blog.sh
sudo bash deploy-blog.sh
```

也可以通过环境变量预填选项：

```bash
sudo env SITE_DOMAIN=blog.example.com ENABLE_HTTPS=yes bash deploy-blog.sh
```

若要使用自定义端口，可设置 `SITE_PORT`，例如 `SITE_PORT=8443`。

### 再次运行以更新配置

重新运行同一命令即可修改域名、HTTPS 设置或端口。上次的配置会保存在 `/etc/myscript-blog.conf` 并作为提示默认值；域名输入 `-` 可清除绑定。每项按回车会保留当前配置；首次安装时 HTTPS 默认启用。重跑脚本会更新 Nginx 配置，但保留你已编辑的博客页面文件。已签发证书会复用，证书到期后由 `certbot.timer` 自动续期。

博客文件位于 `/var/www/myscript-blog`。脚本不会自动修改 DNS 或云平台防火墙；证书签发/续期需要域名正确解析到 VPS，并保持 TCP 80 可从公网访问。通过域名直接访问还需确保实际使用的端口在 VPS 和云平台防火墙中开放；若 HTTP/HTTPS 自动回退到非标准端口，访问地址会显示对应端口。
