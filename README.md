# MyScript

## 在 VPS 上部署简单博客

`deploy-blog.sh` 会在 Ubuntu/Debian VPS 上安装 Nginx，并部署一个无需数据库的静态博客。

### 无需克隆仓库（推荐）

在 VPS 终端运行下面的命令，脚本会逐步询问要绑定的域名和网站端口：

```bash
curl -fsSL https://raw.githubusercontent.com/laterbad/MyScript/main/deploy-blog.sh | sudo bash
```

域名可以留空，之后通过 VPS 公网 IP 访问；端口留空则使用默认值 `8080`。使用域名时，先将域名 DNS 的 A 记录（以及可选的 AAAA 记录）指向 VPS。

### 下载后运行

如果希望先查看脚本再运行，可直接下载单个脚本文件，不需要克隆仓库：

```bash
curl -fsSLo deploy-blog.sh https://raw.githubusercontent.com/laterbad/MyScript/main/deploy-blog.sh
less deploy-blog.sh
sudo bash deploy-blog.sh
```

也可以通过环境变量预填选项，例如 `sudo env SITE_DOMAIN=blog.example.com SITE_PORT=8081 bash deploy-blog.sh`，运行时按提示确认或修改。完成后访问 `http://域名:端口`，或 `http://VPS公网IP:端口`。还需在 VPS 防火墙和云平台安全组中放行所选 TCP 端口。

博客文件位于 `/var/www/myscript-blog`，修改其中的 `index.html` 和 `style.css` 即可更新页面。脚本可重复运行；再次运行会重新生成这两个文件和对应的 Nginx 配置。脚本不会自动配置 DNS 或 HTTPS；域名需先解析到 VPS，HTTPS 需另行配置。
