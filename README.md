# MyScript

## 在 VPS 上部署简单博客

`deploy-blog.sh` 会在 Ubuntu/Debian VPS 上安装 Nginx，并部署一个无需数据库的静态博客。它也可以通过 Let's Encrypt 自动申请 HTTPS 证书，并设置证书自动续期。

### 无需克隆仓库（推荐）

在 VPS 的交互式终端运行下面的命令，按提示依次输入域名、是否启用 HTTPS 和端口。启用 HTTPS 时，在对应提示输入 `y`；不启用则输入 `n`。脚本会在不登记联系邮箱的情况下申请证书，因此不会收到证书到期或账户通知。

```bash
curl -fsSL https://raw.githubusercontent.com/laterbad/MyScript/main/deploy-blog.sh | sudo bash
```

启用 HTTPS 前，先将域名 DNS 的 A 记录（以及可选的 AAAA 记录）指向 VPS，并确保公网可以访问 TCP 80 和你选择的网站端口。端口 80 用于证书签发和 HTTP 跳转；网站端口用于 HTTPS，例如选择 `8443` 后访问 `https://你的域名:8443`。Let's Encrypt 会自动续期证书。如果不启用 HTTPS，默认端口为 `8080`，可通过 VPS 公网 IP 访问。

### 下载后运行

如果希望先查看脚本再运行，可直接下载单个脚本文件，不需要克隆仓库：

```bash
curl -fsSLo deploy-blog.sh https://raw.githubusercontent.com/laterbad/MyScript/main/deploy-blog.sh
less deploy-blog.sh
sudo bash deploy-blog.sh
```

也可以通过环境变量预填选项：

```bash
sudo env SITE_DOMAIN=blog.example.com ENABLE_HTTPS=yes SITE_PORT=8443 bash deploy-blog.sh
```

### 再次运行以更新配置

重新运行同一命令即可修改域名、HTTPS 设置或端口。上次的配置会保存在 `/etc/myscript-blog.conf` 并作为提示默认值；域名输入 `-` 可清除绑定。重跑脚本会更新 Nginx 配置，但保留你已编辑的博客页面文件。已签发证书会复用，证书到期后由 `certbot.timer` 自动续期。

博客文件位于 `/var/www/myscript-blog`。脚本不会自动修改 DNS 或云平台防火墙；证书签发/续期需要域名正确解析到 VPS，并保持 TCP 80 可从公网访问。
