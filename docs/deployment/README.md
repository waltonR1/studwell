# 从零部署指南

按本文从上到下执行，完成一节再进入下一节。适用于 Ubuntu 单机、本地测试 VM 或公网服务器，统一以 Studwell 为示例。首次部署前不需要仓库模板：先处理系统、网络、账号、Node、MySQL 服务和 Git 认证，再拉取代码。只有取得仓库后才生成站点工具、创建应用数据库账号并安装应用配置。

部署后日常发布、迁移、回滚与数据恢复见[运维指南](运维指南.md)。应用约束见[部署与运维](../部署与运维.md)，数据库命令定义见[数据库](../数据库.md)。

| 顺序 | 在哪里/用什么账号 | 做什么 |
| --- | --- | --- |
| 1–2 | 管理机与服务器控制台 | 确定名称，准备 VM/云网络 |
| 3 | Linux 初始管理员 → 站点账号 | 安装基础工具，建立账号，配置 SSH、防火墙和时间 |
| 4–5 | Linux 站点账号，必要时 sudo | 安装 Node，完成 MySQL 安装、配置、启动与 root 改密 |
| 6 | Linux 站点账号 | 创建只读 Git 密钥，验证访问后拉取一次正式仓库 |
| 7 | Linux 已拉取仓库 | 按 SITE 生成并安装工具，不在 Windows 改名 |
| 8–9 | Linux 站点账号/数据库管理员 | 创建应用数据库账号，填写环境文件 |
| 10 | Linux 站点账号 | 安装应用服务、首次发布，公网再分离运行账号 |
| 11–13 | Linux，证书信任需管理机配合 | HTTPS/Nginx、自动维护、验收 |

## 1. 确定本次部署参数

先选择以下参数，后续所有命令保持一致。站点标识采用 1–16 位小写字母和数字，首位为字母。这里只确定名称，尚不运行改名工具。

```bash
SITE=studwell                 # 本站标识；自定义站点可改为 acme
MODE=staging                  # 公网使用 production
BRANCH=master                 # 实际发布分支
REPO_PATH=waltonR1/studwell
DOMAIN="$SITE.test"           # 公网换成真实域名，例如 example.com
WWW="www.$DOMAIN"
BASE="/srv/$SITE"
DOWNLOAD_DIR="$HOME/install-packages"
APP_PORT=3000                 # Node 回环端口；同机各站不能重复
PREVIEW_PORT=80               # 仅本地 IP HTTP 预览；第二站可用 8082
BACKUP_TIME=03:00:00          # 每日北京时间；各站错开执行
```

REPO_PATH 必须填写真实仓库，不含末尾 .git。DOMAIN 与站点标识是独立参数；修改域名要同步 hosts/DNS、证书、Nginx 和后台 Origin。新会话要恢复这些变量，切换账号时也一样。

公网另需准备以下实际资源；example.com、邮箱与 REPLACE 均为占位符，不能直接投入使用。服务器选择仍在支持期内的 Ubuntu Server，正式环境优先 LTS，并先核对本文指定 Node/MySQL 版本及目标发行版依赖。

系统支持期限以 [Ubuntu 官方发布周期](https://ubuntu.com/about/release-cycle)为准。本文生产 Nginx 模板默认监听 IPv4；默认不发布 AAAA。要启用 IPv6，先补齐各 server 的 IPv6 listen、安全组/UFW 与外部探测，再发布 AAAA。

| 参数/资源 | 在何处使用 | 上线前核对 |
| --- | --- | --- |
| 主域名与 www、公网 IPv4 | DNS、Nginx、证书、Origin | A 记录一致；只有 IPv6 全链路可用才发布 AAAA |
| 管理员固定出口 CIDR、云控制台 | 云安全组、UFW、SSH | 22 限管理来源；80/443 公开；APP_PORT/3306 不公开 |
| 独立备份服务器及 SSH 指纹 | 第 12.3 节 SFTP 加密仓库 | 不与网站同一主机/磁盘，容量足够，可独立取回 |
| 告警发件邮箱、SMTP 凭据、收件负责人 | 第 12.4 节 | 支持实际 TLS 端口，收件人能接收并处理故障 |
| RPO / RTO、维护窗口 | 备份频率、恢复演练 | 填写可容许损失与恢复时长，以实际演练验证 |

单机架构：浏览器 → HTTPS Nginx → 127.0.0.1:APP_PORT Node/Worker → 127.0.0.1:3306 MySQL。媒体、删除暂存和搜索目录位于 release 外。单站 APP_PORT 默认 3000；同机多站按下节先规划，再逐站执行。

### 1.1 同一服务器部署多个项目：先分配资源

下面是通用规划示例，不是某台服务器的运行记录；公网域名须换成自己的真实域名。可以部署任意两个或三个项目，但每个 SITE 在整台服务器上必须唯一，包括同一项目的不同环境。

| 资源 | Sinocem 示例 | Studwell 示例 | Pana 示例 |
| --- | --- | --- | --- |
| SITE / 部署账号 | sinocem | studwell | pana |
| 运行账号 | sinocem-app | studwell-app | pana-app |
| 根目录 / systemd 服务 | /srv/sinocem / sinocem.service | /srv/studwell / studwell.service | /srv/pana / pana.service |
| APP_PORT，仅回环 | 3000 | 3001 | 3002 |
| 本机 HTTPS 域名 | sinocem.test | studwell.test | pana.test |
| 正式域名示例，共用 80/443 | sinocem.example.com | studwell.example.com | pana.example.com |
| 本地 IP HTTP 预览端口 | 80 | 8081 | 8082 |
| 正式数据库 | sinocem_production | studwell_production | pana_production |
| DB 用户前缀 | sinocem_app / sinocem_migration / sinocem_backup | studwell_app / studwell_migration / studwell_backup | pana_app / pana_migration / pana_backup |
| 本地备份目录 | /srv/sinocem/backups | /srv/studwell/backups | /srv/pana/backups |
| 每日备份时间（北京时间） | 03:00 | 03:15 | 03:30 |

**端口分三类，不要全部改成同一个数字。** 各 Node/Worker 使用不同 APP_PORT，始终绑定 127.0.0.1；所有站点的 Nginx 域名入口共用 80/443，通过 server_name 和 HTTPS SNI 分流（[Nginx 说明](https://nginx.org/en/docs/http/server_names.html)），不需要让用户在 HTTPS 地址后加应用端口。共享一套 MySQL 时，所有站点都连接回环 3306，通过库名与受限账号区分，不为每个数据库再装一个 MySQL。

同一 IP 的 `http://IP/` 无法判断用户要哪个站点。本地预览默认使用不同 PREVIEW_PORT：第一站 `http://VM_IP/en`，后续站 `http://VM_IP:8081/en`、`http://VM_IP:8082/en`。若希望每站都使用不带端口号的 IP 地址，可在完成基础部署后选择第 1.4、11.5 节的单网卡多 IP 分支。每个监听地址与端口只能有一个 default_server；普通模板仅改变 IP 预览端口，域名 HTTP 仍共用 80。IP 后台依然返回 403；后台走各自 HTTPS 域名。公网模板不提供 IP 预览入口，不开放 8081/8082。

**各站独立，共享服务只安装一次。** 每个站点使用独立 Git 仓库/只读 Deploy Key、Linux 账号、配置、release、媒体、搜索、DB 账号、证书、Nginx 文件和日志前缀。每个 DB 用户只授予本库 `站点名_环境.*` 权限，不授予 `*.*` 或其他站点；用户名按 SITE 唯一，不能用一套运行凭据连接所有库。同一项目的 staging 与 production 若同机部署，也需不同 SITE，例如 acmestg 与 acmeprod。

新服务器先按第 2–5 节安装一次系统基础环境、Node、MySQL 和 Nginx。添加后续站点时，核对已有版本、资源、时间及防火墙即可；仅按第 3 节新增该站账号/目录/管理公钥，然后从第 6 节为该站建立 Git 认证并继续第 7–13 节。不重装数据库、不重置 MySQL root、不覆盖 /etc/mysql/my.cnf 或 mysql.service、不重启共享 MySQL，也不覆盖共享 SSH、journald、logrotate 或其他站的配置。共享服务升级、重启和整机重启都会影响全部站点，必须统一安排维护窗口。

### 1.2 生成多站配置与逐站安装

以下以在已有服务器上新增 pana 为例；先在其独立 Linux 部署账号中恢复本次 SITE、MODE、REPO_PATH、DOMAIN 等变量。第 7 节生成命令使用本次三个参数，而不是改原仓库或手工搜索替换所有数字：

```bash
# 第 1 节规划参数；同机实际使用前先检查是否占用。
APP_PORT=3002
PREVIEW_PORT=8082
BACKUP_TIME=03:30:00
sudo ss -lntp
systemctl list-timers --all --no-pager
# 在完成第 6 节拉取本站代码之后，替换第 7 节的生成命令执行。
APP_PORT="$APP_PORT" PREVIEW_PORT="$PREVIEW_PORT" BACKUP_TIME="$BACKUP_TIME" \
  bash ops/render-site.sh "$SITE" "$PKG"
```

生成器保留旧的两参数用法，默认 3000 / 80 / 03:00:00。自定义参数会写入 runtime.env.example 的 NITRO_PORT、maintenance.env.example 的 APP_PORT、两个 Nginx 模板的 proxy_pass、本地 IP 预览监听及本站 backup.timer。应用端口和预览端口必须不同；实际占用仍需用 ss 和 Nginx 配置检查，生成器不会停止占用者。BACKUP_TIME 使用 24 小时 HH:MM:SS。目标已存在时拒绝覆盖；更新已部署工具先生成到新的审核目录，保留原配置及回退副本，不覆盖运行配置。

继续第 8–10 节时，SQL 与四份配置必须全部属于本站。runtime.env 的 NITRO_PORT 与 maintenance.env 的 APP_PORT 必须一致，NUXT_ADMIN_ORIGIN 必须为本站 `https://域名`。启动后核对 health 检查的是本站端口，不能把其他站返回的 200 当成发布成功。第二站仍使用自己的 systemd User/Group、WorkingDirectory、EnvironmentFile 和日志标识。

配置第 11 节时，每站安装自己的 `/etc/nginx/sites-available/$SITE` 和对应链接，不覆盖 nginx.conf、其他站点或已经在用的 default 链接。新增 vhost 后执行 nginx -t，再 reload；既有监听不变时无需重启 Nginx。reload 返回只说明已发送重载请求，等新 worker 接管后再验证证书及页面；失败查 journal，不关闭 TLS 校验。证书 SAN 只需覆盖本站主域名及其 www，每站单独 Certbot cert-name 与 webroot 续期配置；共享 /var/www/acme 可以，但不能停整个 Nginx 给第二站做 standalone 签发。

**已有 Nginx 的公网第二站，首次签发改用临时 HTTP webroot vhost。** 在第 11.2 节跳过 stop nginx 和 standalone 命令，先设置 DOMAIN/WWW/LISTEN，确认域名解析和公网 80 可达。下面仅创建本站尚不存在的配置：

```bash
WWW="www.$DOMAIN"
LISTEN=''
sudo install -d -m 0755 /var/www/acme
if sudo test -e "/etc/nginx/sites-available/$SITE" || sudo test -L "/etc/nginx/sites-available/$SITE" || sudo test -e "/etc/nginx/sites-enabled/$SITE" || sudo test -L "/etc/nginx/sites-enabled/$SITE"; then
  echo '本站配置已存在：停止，先核对，不覆盖已有配置。' >&2
  exit 1
fi
printf 'server {\n listen 80;\n server_name %s %s;\n location ^~ /.well-known/acme-challenge/ { root /var/www/acme; }\n location / { return 503; }\n}\n' "$DOMAIN" "$WWW" | sudo tee "/etc/nginx/sites-available/$SITE" >/dev/null
sudo ln -s "/etc/nginx/sites-available/$SITE" "/etc/nginx/sites-enabled/$SITE"
sudo nginx -t
sudo systemctl reload nginx
```

等待本站临时 vhost 接管，按第 11.4 节创建 challenge 探针并从外网验证主域名及 www 都能读到预期内容，再签发；此时不安装 HTTPS 最终模板。验证通过后：

```bash
sudo /snap/bin/certbot certonly --webroot -w /var/www/acme --dry-run --cert-name "$DOMAIN" -d "$DOMAIN" -d "$WWW"
sudo /snap/bin/certbot certonly --webroot -w /var/www/acme --cert-name "$DOMAIN" -d "$DOMAIN" -d "$WWW"
CERT="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"
KEY="/etc/letsencrypt/live/$DOMAIN/privkey.pem"
```

按第 11.4 节先验证 challenge 从外网可达，临时 vhost 重载生效后再签发，失败保留其他站服务。第 11.3 节以 production 模板替换本站临时文件，沿用已有链接（跳过 ln -s 和删除 default），nginx -t 后 reload（跳过 restart），验证本站证书与所有既有站点。然后完成第 11.4 节续期及 hook。这样添加第二站不会为了签证书停掉第一站。参数及前提可核对 [Certbot webroot 说明](https://eff-certbot.readthedocs.io/en/stable/using.html#webroot)。

本地部署者的 hosts 为每个域名添加同一 VM_IP，并分别生成/安装各站叶证书；其他局域网设备无需修改 DNS/hosts，使用各自 IP 预览端口。只为本地预览开放实际使用的端口，并限定局域网来源，例如第二站：

```bash
# 仅本地分支；LAN_IF/LAN_CIDR 与第 2 节的实际网络一致。
sudo ufw allow in on "$LAN_IF" from "$LAN_CIDR" to any port "$PREVIEW_PORT" proto tcp
sudo ufw status verbose
```

Node APP_PORT 和 MySQL 3306 均不开放给局域网或公网。云安全组只公开域名入口 80/443，管理 SSH 限制来源；不因新增站点而放开应用端口。

### 1.3 多站备份、恢复与共同故障范围

各站使用各自的 backup.service/timer、维护锁、备份 DB 账号和 `/srv/$SITE/backups/$SITE-时间戳`。备份只停止本站应用及 Worker，MySQL 和其他站继续运行；不能在本站备份脚本中 stop mysql 或 stop nginx。脚本锁按站点隔离，不能阻止另一站同时构建、备份或恢复。

按实测耗时错开 timer，示例相隔 15 分钟只是起点；大站备份、压缩、构建与 restic 上传也要避开彼此的资源高峰。共享主机仍需人工协调发布/备份窗口，现有脚本不提供跨站总锁或自动排队。任务未结束时不要仅凭预约时间已过就启动另一项重负载维护。

离机备份按站点分开 SFTP 账号/chroot/repo、上传私钥和 restic 密码，快照 tag 与 SITE 一致；例如各自 `站点名-backup:/repo`，不要把不同站都写入同一个 `/repo` 账号而误用同一密码或 prune 策略。备份端保留规则、容量、独立密码保管及取回演练也按站验收。每日备份各自巡检新鲜度，不能以 A 站上传成功证明 B 站有离机副本。

恢复时只操作已确认的目标库、持久目录和本站服务；检查归档 metadata 的 database、hostname、release_path 与目标映射，不对整台 MySQL 实例执行覆盖恢复。隔离演练的 3307/3011 默认端口全机同一时刻只能用一组，另一演练发现占用应退出或另行规划；不能抢占另一个恢复进程。不同库/目录只是权限与操作边界，多个站仍共享内核、磁盘、MySQL 和 Nginx，整机故障会同时影响全部站点。

每站按第 12.4 节安装独立 monitor/alert 配置，HTTP 探针 URL 必须是本站域名，CHECK_UNITS、BACKUP_ROOT、OFFSITE_STAMP 都指向本站；监测端保持各自负责人和外部告警。监测模板的磁盘阈值反映同一文件系统的总占用，应同时评估所有站的 releases、node_modules、媒体、备份、MySQL 和日志增长。资源不足时不要并行构建多个站，也不能仅以“当前能打开页面”判断生产容量足够。

上线/新增站点后，从外部逐个验证：域名及 www 跳转、各自 Cookie/Origin 和后台权限、页面与媒体、应用进程 cwd/端口、跨库访问拒绝、各站备份及独立恢复。若安排整机重启，再逐站确认自动启动和 timer；验证新站时也要复查旧站，防止错误 vhost、共享服务改动或端口占用影响既有业务。

### 1.4 可选：单网卡多 IP 的局域网预览

如果只是不想在第二站地址后写端口，可以在同一张桥接网卡上增加一个 IPv4 地址，仍共用现有网关。通用示例：第一站使用 192.168.1.50，第二站使用已预留的 192.168.1.60，第三站另选不同的地址；这些仅为文档示例，不代表任何实际服务器，也不能直接当成空闲地址使用。

该分支只改变公开页面的局域网 HTTP 入口：第二站可用 `http://附加IP/en`，原来的 `http://主IP:预览端口/en` 可保留兼容；Node APP_PORT、数据库、HTTPS 域名、运行账号与备份依然按站点区分。增加 IP 不会自动创建 DNS/hosts 记录，也不会让其他设备自动信任证书。

执行顺序：先按第 1.1–1.3、2–11.3 节完成各站的标准部署和访问检查，再按第 11.5 节增加附加地址，最后完成第 12–13 节的备份与验收。已有正常运行的站点可直接进入第 11.5 节，不重复建库或首次发布。

第 11.5 节适用于 NetworkManager 管理的 Ubuntu 局域网服务器/VM：保留主连接的 DHCP、DNS 和默认网关，用独立 root 服务与 NetworkManager dispatcher 添加附加 IP。不要盲目把 DHCP 和静态附加地址混写进主连接；网络管理器可能一直等待就绪，导致依赖 network-online.target 的 Nginx 延迟启动。使用 networkd 或其他网络管理器时，不直接套用该 dispatcher 分支。公网云服务器的额外 IP 还需由云平台分配并允许使用，不能自行挑地址套用本地方案。

## 2. 准备服务器和网络（选择一个分支）

### 2.1 本地 VMware：单桥接网卡

创建 Ubuntu 64 位虚拟机，4 vCPU、6 GB、80 GB，**只配置一张桥接网卡**，桥接到宿主机正在使用的物理以太网或 Wi-Fi，接入可信的私有局域网。不要选择 VPN/TUN、VMnet1 或 VMnet8 作为物理上联网卡，也不需要额外 Host-only 网卡。

在 VMware 虚拟网络编辑器中确认 VMnet0 桥接到正确的物理网卡；Windows 物理网卡属性应已安装并启用 VMware Bridge Protocol。若 VM 日志提示 VMnet0 桥接未运行或网卡启动即断开，先按 VMware 的修复方式恢复桥接组件，再连接 VM 网卡并检查 DHCP；仅切换 VM 的网络模式无法修复宿主机缺失的桥接驱动。

本地验证分两条访问路径：

| 访问者 | 访问方式 | 客户端需要配置什么 |
| --- | --- | --- |
| 部署者本机 | https://studwell.test | 本机 hosts 指向 VM 的局域网 IP，并信任 mkcert CA |
| 其他局域网设备 | http://VM的局域网IP | 无需 hosts、DNS 或证书配置；用于页面访问和适配预览 |

IP HTTP 入口不跳转到域名；后台及 /api/admin 仅通过域名 HTTPS 使用，IP 入口返回 403。正式登录和安全 Cookie 的测试走 HTTPS。不要在 IP HTTP 入口验证敏感业务。公网部署继续使用第 2.2 节和公网 Nginx 模板，不开放该预览入口。

示例局域网为 192.168.1.0/24，VM 地址示例为 192.168.1.50。应以实际网段为准：桥接后 VM 与其他设备处于可互通的局域网，路由器默认网关负责出网。禁止在路由器配置该 VM 的公网端口映射、DMZ 或公网隧道，并检查 IPv6 入站策略；仅使用私网地址不等于已经阻止公网访问。若网络有访客隔离、无线客户端隔离或 VLAN ACL，需要网络侧允许这些设备互通。

从 ISO 开始时，先完成系统安装，再运行下文的 Linux 命令：

1. 在 VMware 选择新建虚拟机、Linux / Ubuntu 64 位，建立新的 80 GB 虚拟磁盘，挂载 Ubuntu Desktop amd64 的 `.iso` 文件。Windows 隐藏扩展名时，不要把 ISO 当成普通文件夹。宿主机还要留出 Windows 和其他应用的内存；重装验证时关闭旧 VM，避免同时运行两台 6 GB VM 导致大量换页。
2. 从光盘启动并选择安装 Ubuntu。基础 Desktop 安装即可，项目不要求预装开发工具、Node、MySQL 或额外编译环境。磁盘操作前确认当前为新 VM、目标为新建虚拟磁盘；不选择宿主机物理磁盘或旧 VM 的数据盘。
3. 时区选择 Asia/Shanghai，创建初始管理员（例如 vmadmin），保存其密码。站点标识 SITE 可以与该账号不同，后面会另建站点账号。安装期间保持桥接网络可出网；文件复制和系统配置完成之前不开始部署。
4. 安装完成后重启，断开安装 ISO，从虚拟硬盘启动并登录。执行 `findmnt -n -o SOURCE /`、`cat /etc/os-release` 和 `id`，确认根文件系统来自安装后的磁盘分区而非 Live 环境的 overlay，并核对系统版本和当前账号。
5. 在 VM 控制台打开终端，恢复第 1 节部署参数，继续下面的网络检查。尚未安装或启用 SSH 时先使用控制台，不假定空白 Desktop 已能通过 SSH 登录；第 3 节会安装 openssh-server，确认服务可用后再从管理机连接。

先通过局域网 DHCP 获取地址，在 VM 控制台执行：

```bash
ip -br addr
ip route
nmcli device status
nmcli connection show
```

确认唯一业务网卡的私网 IPv4、默认网关和 DNS。记录实际参数，后面的防火墙、hosts、证书复制和验收沿用这些值；以下只是示例，不能原样套用：

```bash
VM_IP=192.168.1.50
LAN_CIDR=192.168.1.0/24
LAN_IF=ens33
```

建议为 VM 保持固定地址：可以使用路由器的 DHCP 地址保留（不修改路由器 DNS），或者在已核对 DHCP 地址池后选择池外空闲静态地址。DHCP 也可用于首次验证，但地址变化后部署者本机的 hosts 必须同步；其他设备仍按当前 IP 访问。新旧 VM 不得同时使用同一静态 IP。

若选择静态地址，在控制台按实际连接名、网关、DNS 和掩码配置，保留控制台用于恢复。下面示例采用 /24；实际网络不同则同步调整：

```bash
LAN_CONN='实际桥接网卡的连接名'
LAN_GW=192.168.1.1
LAN_DNS=192.168.1.1
sudo nmcli connection modify "$LAN_CONN" ipv4.method manual ipv4.addresses "$VM_IP/24" ipv4.gateway "$LAN_GW" ipv4.dns "$LAN_DNS" ipv4.ignore-auto-dns yes ipv6.method disabled
sudo nmcli connection up "$LAN_CONN"
ip -br addr
ip route
```

Desktop 若以 Netplan 作为 NetworkManager 后端，原安装配置中的 dhcp4: true 可能被合并保留。若改为静态后仍为 auto 或同时保留 DHCP 地址，先用 `sudo netplan get` 核对实际配置键，再执行下方分支；LAN_ID 是 Netplan 键名，不是网卡名。确认远程可连接后再接受配置：

```bash
LAN_ID=lan # 示例；替换成 sudo netplan get 显示的实际键名
sudo netplan set "ethernets.$LAN_ID.dhcp4=false"
sudo netplan try
# 在另一终端确认地址可连接，再回到控制台按 Enter 接受。
sudo nmcli connection up "$LAN_CONN"
ip -br addr
ip route
```

Server 若使用 networkd，则合并现有 Netplan 配置，保留正确的地址、默认路由与 DNS，再在控制台使用 `sudo netplan try`。不要覆盖云厂商配置。只需宿主机访问时也可选单 NAT 网卡，但其他物理局域网设备通常不能直接访问 NAT 私网 IP，因此不作为本文多设备访问的主线。

### 2.2 公网服务器

购买 Ubuntu Server LTS x86_64 云主机；配置 VPC、固定公网地址或云厂商的弹性公网 IP，保持厂商提供的 DHCP/路由/cloud-init 配置。公网 IP 可能经 NAT 映射，并非服务器本地网卡上的地址，不应直接将公网 IP 写入 Nginx listen。安全组入站：80/443 面向业务访问者，22 仅管理固定 IP/CIDR 或 VPN/堡垒机；禁止各站 APP_PORT 和 3306。出站需软件源、GitHub、DNS、NTP、ACME 等实际依赖。域名 A 指向公网 IPv4，只有已配置并验证 IPv6 才发布 AAAA。www 同样解析。中国大陆地域上线前向服务商核实备案、域名及接入合规要求；按实际部署地域确认适用要求。
此阶段只检查网络与管理入口，不安装仓库模板。完成后进入 Linux 系统初始化。

## 3. 系统、站点账号、SSH 与防火墙

执行位置：Linux 安装时创建的管理员账号。

```bash
sudo apt update
sudo apt upgrade
sudo apt install curl git xz-utils ca-certificates openssl ufw openssh-server chrony nginx logrotate
sudo systemctl enable --now ssh.service
systemctl is-active ssh.service
sudo timedatectl set-timezone Asia/Shanghai
sudo systemctl enable --now chrony
chronyc tracking
chronyc sources -v
```

**先确认时间同步成功，不能只看 chrony 为 active。** `chronyc tracking` 的 Leap status 应为 Normal，`chronyc sources -v` 至少有一个 `*` 选中源；尚未同步时先等待并检查 DNS、网络和时间源，暂停后续安装。

若默认源不可达，可按机构或提供商文档配置可达的受信时间源。新版本 Ubuntu 默认使用 NTS，还需要 TCP 4460；普通 NTP 使用 UDP 123。若时间源域名解析成 `198.18.0.0/15` 等代理 Fake-IP，先处理 DNS/代理对 NTP 的影响：HTTPS 能访问不代表 UDP 校时可用，不把 Fake-IP 当真实 NTP 地址。必要时通过受信解析服务核验提供商真实地址；例如可用 `curl -fsS 'https://dns.alidns.com/resolve?name=ntp.aliyun.com&type=A'` 查看阿里云公共 NTP 的 A 记录，不关闭 TLS 校验。固定地址需按提供商信息定期复核。

下面是明确选择普通 NTP 的替代分支，正常使用默认 NTS 时跳过。先将 NTP1/NTP2 替换为已核验、实际可达的时间源；DNS 正常时可填提供商域名，Fake-IP 环境需先修复解析或填已核验的真实地址。不要照抄某台测试 VM 的临时 IP。阿里云公共时间源范围见[提供商说明](https://www.alibabacloud.com/help/en/ecs/user-guide/alibaba-cloud-ntp-server/)。

```bash
NTP1=REPLACE_WITH_TRUSTED_NTP_ADDRESS_1
NTP2=REPLACE_WITH_TRUSTED_NTP_ADDRESS_2
sudo install -d -m 0755 /etc/chrony/sources.d
# 仅在改用普通 NTP 时停用默认 NTS 源，保留原文件供恢复；不要混入不可达的认证源。
if [ -f /etc/chrony/sources.d/ubuntu-ntp-pools.sources ]; then
  sudo mv -n /etc/chrony/sources.d/ubuntu-ntp-pools.sources /etc/chrony/sources.d/ubuntu-ntp-pools.sources.disabled
fi
printf 'server %s iburst\nserver %s iburst\n' "$NTP1" "$NTP2" | sudo tee /etc/chrony/sources.d/deployment-ntp.sources >/dev/null
if ! grep -qE '^sourcedir[[:space:]]+/etc/chrony/sources.d([[:space:]]|$)' /etc/chrony/chrony.conf; then
  printf '\nsourcedir /etc/chrony/sources.d\n' | sudo tee -a /etc/chrony/chrony.conf >/dev/null
fi
sudo systemctl restart chrony
sudo chronyc burst 4/4
# 只在当前初装阶段、应用和数据库尚未运行时允许步进校正。
sudo chronyc makestep
chronyc waitsync 30 0.1 0 2
chronyc tracking
chronyc sources -v
```

waitsync 返回失败或仍未选中时间源时，停止并排查；不要凭重启服务就继续。若需要保留 NTS，应配置可达的受信 NTS 服务，而非执行上述普通 NTP 分支。

以上只安装本流程使用的系统工具。编辑器和诊断工具按需选择。原生依赖优先使用匹配平台的预编译包；只有 npm ci 明确要求源码编译时，才按具体报错补充构建工具，不预先安装整套编译环境。

使用系统受信时间源；升级内核后按需重启并重新登录。以下 SITE/MODE 使用第 1 节选定值：

```bash
id "$SITE" || sudo adduser "$SITE"
sudo usermod -aG sudo "$SITE"
sudo hostnamectl set-hostname "$SITE-$MODE"
sudo install -d -o "$SITE" -g "$SITE" -m 0750 "$BASE"
sudo -iu "$SITE"
```

以上最后一条会切到站点账号。**在新会话重新执行第 1 节参数块**，然后确认 `id -un` 与 SITE 相同。后续命令均在该账号执行；需要管理员权限的命令带 sudo。

### 3.1 管理 SSH

管理机创建或选择现有 SSH 密钥，把公钥加入 Linux 站点账号的 ~/.ssh/authorized_keys（目录 700，文件 600）。从第二终端实测密钥登录及 sudo，保留原连接和控制台。没有验证之前不关闭密码认证。

### 3.2 防火墙（只执行匹配的分支）

先检查既有规则 `sudo ufw status numbered`。本地使用第 2.1 节核对的桥接网卡 LAN_IF 和允许访问的局域网 LAN_CIDR；允许需要访问的内网网段，不限制为仅部署者本机。若有其他可路由的内网网段，按需为其补充同样规则，不放行公网来源：

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
for port in 22 80 443; do sudo ufw allow in on "$LAN_IF" from "$LAN_CIDR" to any port "$port" proto tcp; done
sudo ufw enable
sudo ufw status numbered
```

公网先替换 ADMIN_CIDR，22 仅管理网段或 VPN/堡垒机，80/443 按业务开放：

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from ADMIN_CIDR to any port 22 proto tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo ufw status numbered
```

云安全组与 UFW 同时生效，各站 APP_PORT 和 3306 不开放；检查 IPv6 规则，避免额外宽泛规则抵消限制。成功标准：新 SSH 会话可用，默认路由、DNS、时间同步正确。

## 4. 安装 Node.js（无需 Git 仓库）


项目要求 Node >=24.22.1 <25，并检查内置 Undici；npm 使用所选 Node 官方包附带的版本。新部署需选择兼容且安全的补丁，来源 https://nodejs.org/en/download/ 。以下以 x86_64 安装包为例；ARM 需另选包且重新构建原生依赖。下载后从官方发布页验证签名/可信 SHA256，不仅依赖同一下载通道的摘要。若历史包不可用则从官方归档选受支持版本并测试，不猜测下载地址。

```bash
install -d -m 0700 "$DOWNLOAD_DIR"
cd "$DOWNLOAD_DIR"
V=24.22.1
curl -fLO "https://nodejs.org/dist/v$V/node-v$V-linux-x64.tar.xz"
curl -fLO "https://nodejs.org/dist/v$V/SHASUMS256.txt"
curl -fLO "https://nodejs.org/dist/v$V/SHASUMS256.txt.sig"
curl -fL https://raw.githubusercontent.com/nodejs/release-keys/HEAD/gpg/pubring.kbx -o nodejs.kbx
command -v gpg >/dev/null || sudo apt install gpg
gpg --no-default-keyring --keyring "$DOWNLOAD_DIR/nodejs.kbx" --verify SHASUMS256.txt.sig SHASUMS256.txt
grep "  node-v$V-linux-x64.tar.xz$" SHASUMS256.txt | sha256sum -c -
```

验证成功后：

```bash
sudo install -d /opt/nodejs
sudo tar -xJf "node-v$V-linux-x64.tar.xz" -C /opt/nodejs
sudo ln -s /opt/nodejs/node-v$V-linux-x64 /opt/nodejs/current
for x in node npm npx; do sudo ln -s "/opt/nodejs/current/bin/$x" "/usr/local/bin/$x"; done
node -v
npm -v
```

不要覆盖已有同名可执行文件或混用 apt Node 与独立安装。后续在仓库执行 runtime:check。


## 5. 安装并启动 MySQL（无需 Git 仓库）


从 MySQL 官方下载 Linux Generic x86_64 glibc 2.28 版本，下例使用 8.4.11。安装包放入 DOWNLOAD_DIR，下载及签名校验通过后才解压。只适用于空白机器，无已有 mysqld 或 /var/lib/mysql 数据；已有数据库使用迁移方案，不初始化覆盖。

```bash
cd "$DOWNLOAD_DIR"
MYSQL_PACKAGE=mysql-8.4.11-linux-glibc2.28-x86_64.tar.xz
curl -fLO "https://cdn.mysql.com/Downloads/MySQL-8.4/$MYSQL_PACKAGE"
curl -fLO "https://cdn.mysql.com/Downloads/MySQL-8.4/$MYSQL_PACKAGE.asc"
curl -fL https://repo.mysql.com/RPM-GPG-KEY-mysql-2025 -o mysql-key.asc
gpg --show-keys --with-colons mysql-key.asc
# 将指纹与 MySQL 官方签名说明核对一致后再导入使用
gpg --batch --yes --dearmor -o mysql.gpg mysql-key.asc
gpg --no-default-keyring --keyring "$DOWNLOAD_DIR/mysql.gpg" --verify "$MYSQL_PACKAGE.asc" "$MYSQL_PACKAGE"
sudo install -d /opt/mysql /etc/mysql
sudo tar -xJf mysql-8.4.11-linux-glibc2.28-x86_64.tar.xz -C /opt/mysql
sudo chown -R root:root /opt/mysql/mysql-8.4.11-linux-glibc2.28-x86_64
sudo chmod -R a+rX /opt/mysql/mysql-8.4.11-linux-glibc2.28-x86_64
sudo ln -s /opt/mysql/mysql-8.4.11-linux-glibc2.28-x86_64 /opt/mysql/current
getent group mysql || sudo groupadd --system mysql
id mysql || sudo useradd --system -g mysql -s /usr/sbin/nologin mysql
sudo install -d -o mysql -g mysql -m 0750 /var/lib/mysql /var/log/mysql /var/lib/mysql-files
ldd /opt/mysql/current/bin/mysqld
```

公钥指纹核对依据为 [MySQL 官方签名说明](https://dev.mysql.com/doc/refman/8.4/en/checking-gpg-signature.html)。下载失败、签名不通过或程序目录对 mysql 用户不可读/不可遍历时，停止后续初始化。不要只凭压缩包存在就继续。

安装 ldd 报出的系统依赖。若缺少 libaio.so.1，而发行版只提供 libaio.so.1t64，先核对 ABI 兼容性，再考虑以下局部兼容办法：`sudo apt install libaio1t64`、`sudo install -d /opt/mysql/compat`、`sudo ln -s /usr/lib/x86_64-linux-gnu/libaio.so.1t64 /opt/mysql/compat/libaio.so.1`。不全局修改库路径；其他缺失依赖需根据发行版处理。正常系统无需该链接。再次用 `LD_LIBRARY_PATH=/opt/mysql/compat ldd /opt/mysql/current/bin/mysqld` 检查无 not found。


在拉取代码之前直接建立 MySQL 基础配置；以下内容不依赖仓库文件，只用于空白服务器。

```bash
sudo tee /etc/mysql/my.cnf >/dev/null <<'EOF'
[client]
socket=/run/mysqld/mysql.sock
[mysqld]
user=mysql
basedir=/opt/mysql/current
datadir=/var/lib/mysql
socket=/run/mysqld/mysql.sock
pid-file=/run/mysqld/mysqld.pid
port=3306
bind-address=127.0.0.1
mysqlx=OFF
character-set-server=utf8mb4
collation-server=utf8mb4_0900_ai_ci
default-time-zone='+08:00'
local-infile=OFF
secure-file-priv=/var/lib/mysql-files
skip-name-resolve=ON
innodb-buffer-pool-size=512M
max-connections=100
log-error=/var/log/mysql/error.log
slow-query-log=ON
slow-query-log-file=/var/log/mysql/slow.log
long-query-time=2
binlog-expire-logs-seconds=604800
EOF
sudo tee /etc/systemd/system/mysql.service >/dev/null <<'EOF'
[Unit]
Description=MySQL 8.4 Server
After=network.target
[Service]
Type=notify
User=mysql
Group=mysql
Environment=LD_LIBRARY_PATH=/opt/mysql/compat
RuntimeDirectory=mysqld
RuntimeDirectoryMode=0755
ExecStart=/opt/mysql/current/bin/mysqld --defaults-file=/etc/mysql/my.cnf
Restart=on-failure
RestartSec=5s
TimeoutStartSec=180s
TimeoutStopSec=180s
[Install]
WantedBy=multi-user.target
EOF
sudo chmod 0644 /etc/mysql/my.cnf /etc/systemd/system/mysql.service
sudo install -d -o mysql -g mysql /run/mysqld
```

确认数据目录为空后，初始化一次（临时 root 密码写入错误日志，注意保密）：

```bash
sudo env LD_LIBRARY_PATH=/opt/mysql/compat /opt/mysql/current/bin/mysqld --defaults-file=/etc/mysql/my.cnf --initialize --user=mysql
sudo systemctl daemon-reload
sudo systemctl enable --now mysql.service
for x in mysql mysqladmin mysqldump; do sudo ln -s "/opt/mysql/current/bin/$x" "/usr/local/bin/$x"; done
sudo grep 'temporary password' /var/log/mysql/error.log
mysql --connect-expired-password -u root -p
```

交互 SQL 中执行 `ALTER USER 'root'@'localhost' IDENTIFIED BY '独立强密码';`（替换为密码管理器生成值，避免命令行参数或共享日志）。核对无匿名账号、无远程 root、无不需要的 test 库，再 `EXIT;`。若客户端也缺库，先按 ldd 结果安装依赖，不直接修改全局动态库。生产需额外监控慢日志、binlog、磁盘和数据库配置，模板中的 512M buffer pool/100 连接应按实际负载和内存调整。



成功标准：mysql.service active，3306 仅监听回环，管理员可连接并已完成 root 改密。已有数据目录不得再次初始化。应用数据库与受限账号在第 8 节按模板创建。

## 6. Git 认证通过后拉取仓库

执行位置：Linux 站点账号。此时系统工具、DNS、时间、SSH 出站、Node 和 MySQL 服务已准备好。

已有可用 Deploy Key 时先执行 `ssh -T "git@github-$SITE"`；确认认证成功后直接进入 6.2，保留现有私钥及 Host 配置，不重新生成密钥或修改 GitHub。服务器更换用户时可受控迁移同一私钥并恢复 600 权限。GitHub 的 2FA 不要求 SSH 拉取时再次登录网页。

### 6.1 创建只读 Deploy Key

```bash
install -d -m 0700 "$HOME/.ssh"
ssh-keygen -t ed25519 -f "$HOME/.ssh/${SITE}_deploy" -C "$SITE-deploy"
cat "$HOME/.ssh/${SITE}_deploy.pub"
```

不要覆盖已有密钥。将输出的公钥添加到实际 GitHub 仓库 Settings → Deploy keys，不勾选 Allow write access。私钥留在服务器。下面不依赖仓库内模板；首次使用且 ~/.ssh/config 尚无该 Host 时追加，已有配置则手动合并同名段：

```bash
cat >> "$HOME/.ssh/config" <<EOF
Host github-$SITE
    HostName ssh.github.com
    Port 443
    User git
    IdentityFile $HOME/.ssh/${SITE}_deploy
    IdentitiesOnly yes
    ServerAliveInterval 30
    ServerAliveCountMax 6
EOF
chmod 0600 "$HOME/.ssh/config"
ssh -T "git@github-$SITE"
```

首次连接核对 [GitHub 官方指纹](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints)。认证成功但不提供 shell 时退出码可能为 1；必须确认成功消息后再 clone。若失败，检查 Deploy Key、仓库授权、DNS、出站 443 与文件权限，不关闭主机密钥检查。

### 6.2 拉取一次正式源码

```bash
git clone --single-branch --branch "$BRANCH" "git@github-${SITE}:${REPO_PATH}.git" "$BASE/app"
cd "$BASE/app"
git remote -v
git rev-parse HEAD
npm run runtime:check
```

runtime:check 使用 Node 内置能力，不要求先 npm ci。已有 clone 时不重复拉取：核对仓库、分支与提交；首次发布脚本固定使用 BASE/app，因此已有仓库位于其他位置时，先确认它是否承担业务，不直接搬动运行中的目录；在 BASE/app 准备发布仓库后再继续。

成功标准：Git 认证通过，BASE/app 是所需仓库，runtime:check 通过。只有此时开始使用 ops 文件。

大文件传输反复中断时，可按[运维指南](运维指南.md#git-大文件传输中断时复制源码)使用管理机上的 Git bundle 传入已提交源码，再继续第 7 节。

## 7. 在 Linux 生成改名工具并安装

```bash
SOURCE_REPO="$BASE/app"
PKG="$BASE/deploy-tools"
cd "$SOURCE_REPO"
APP_PORT="$APP_PORT" PREVIEW_PORT="$PREVIEW_PORT" BACKUP_TIME="$BACKUP_TIME" \
  bash ops/render-site.sh "$SITE" "$PKG"
install -d -m 0750 "$BASE"/{releases,shared,media,media/uploads,.data,search,scripts,logs}
install -d -m 0700 "$BASE"/{config,backups}
install -m 0750 "$PKG"/scripts/*.sh "$BASE/scripts/"
for f in "$BASE"/scripts/*.sh; do bash -n "$f" || exit 1; done
```

render-site.sh 同时替换内容和文件名，不修改原仓库，不修改运行中的服务；目标目录已存在会拒绝覆盖。后续安装必须使用 PKG 下生成的模板，不能混用原始 ops/templates。默认 Studwell 和自定义名称都走同一流程。

如需 SSH 加固，现在才有模板可用。确认第二终端密钥登录与 sudo 后，将 `$PKG/templates/sshd-hardening.conf.example` 安装为 `/etc/ssh/sshd_config.d/00-${SITE}-hardening.conf`，执行 sshd -t、sshd -T 检查实际配置，再 reload 实际 ssh 服务或 socket。保留控制台与旧连接。

### 7.1 example 中的 studwell 在哪一步替换

三个仓库的 ops 源模板统一保留 `studwell`，这是部署标识占位示例。第 7 节在 Linux 拉取仓库后调用 `ops/render-site.sh`，第一个参数 SITE 决定替换结果，第二个参数 PKG 决定生成目录；不是 Nuxt 启动时替换，也不需要在 Windows 手工改整个仓库。

例如新建 pana 站点，在本站仓库根目录执行以下命令（同机端口按规划填写；已生成的运行目录不要重复执行）：

```bash
APP_PORT=3002 PREVIEW_PORT=8082 BACKUP_TIME=03:30:00 \
  bash ops/render-site.sh pana /srv/pana/deploy-tools
```

脚本复制 ops 下的 scripts、systemd、templates、tests 到输出目录，再替换副本中的小写 `studwell` 和全大写 `STUDWELL`，同时修改包含小写标识的文件名。原仓库不变；混合大小写的显示名称 Studwell、应用源码和网站内容不在自动改名范围。

| 源模板示例 | SITE=pana 时的生成结果 |
| --- | --- |
| /srv/studwell | /srv/pana |
| studwell_app / studwell_staging | pana_app / pana_staging |
| studwell.service / studwell-backup.timer | pana.service / pana-backup.timer |
| STUDWELL_DEPLOY_LOCK_HELD | PANA_DEPLOY_LOCK_HELD |
| runtime.env.example | 文件名不变，内容中的站点标识改为 pana |

`.example` 扩展名会保留，生成后仍是模板。第 9 节的 install 命令才把 `$PKG/templates/runtime.env.example` 复制为 `$BASE/config/runtime.env`，其余配置同理；后续统一使用生成的 PKG，不直接安装原仓库的 ops/templates。

生成器只做站点标识与 APP_PORT、PREVIEW_PORT、BACKUP_TIME 的配置生成，不创建 Linux/DB 账号，不生成业务密码或证书，也不根据 MODE、DOMAIN、REPO_PATH 自动完成正式部署。以下仍按后续章节填写：

- `REPLACE_*`：数据库密码、SMTP 授权码等真实值，填入服务器私有配置，不回写源模板。
- 生产数据库：生成后仍默认 `${SITE}_staging`，第 8–9 节把 SQL 和四份配置统一改为实际 `${SITE}_production`。
- 正式域名：runtime.env 的 NUXT_ADMIN_ORIGIN 改为真实 HTTPS Origin；第 11 节再替换 Nginx 的 @DOMAIN@、@WWW@、@CERT@、@KEY@、@LISTEN@。
- 仓库与分支：第 6 节使用实际 REPO_PATH，第 9 节 maintenance.env 的 BRANCH 与部署分支一致。

已运行站点更新工具时，先在新审核目录生成并比较，再按运维指南保留配置与回退副本安装；不删除正在使用的 deploy-tools 来绕过“目录已存在”保护，也不对整个项目全局替换 studwell。

## 8. 创建应用数据库与受限账号

按 MODE 核对 SQL 和四份配置中的库名：staging 用 `${SITE}_staging`，production 用 `${SITE}_production`。模板默认 staging，生产在创建库和账号前就要统一改好，不能只改 runtime.env。maintenance.env 的 BRANCH 与第 1 节保持一致，HEALTH_PATH 指向启用且直接返回 200 的页面。runtime.env 的 NUXT_ADMIN_ORIGIN 必须是 `https://$DOMAIN`。


为三个应用数据库身份分别生成密码，在受控终端各执行一次 `openssl rand -hex 32`，分别存入密码管理器并标记为运行、迁移和备份密码。hex 字符避免 URI 转义及 shell 解析问题。生产必须重新生成，不复用测试凭据。

先复制已按 SITE 改名的 SQL 模板到私有配置目录，再用自己熟悉的 Linux 编辑器打开该文件：

```bash
ACCOUNT_SQL="$BASE/config/mysql-accounts.sql"
install -m 0600 "$PKG/templates/mysql-accounts.sql.example" "$ACCOUNT_SQL"
printf '需要编辑的文件：%s\n' "$ACCOUNT_SQL"
```

将文件内所有 `${SITE}_staging` 对应的实际库名统一改成第 1 节选定的 `${SITE}_${MODE}`，并分别替换 REPLACE_APP_PASSWORD、REPLACE_MIGRATION_PASSWORD、REPLACE_BACKUP_PASSWORD。这里说的是文件中的实际名称，例如 sinocem_staging；SQL 文件不会展开 shell 变量。保持模板中的三类账号权限不变。保存后检查占位符；如果仍有匹配输出，停止并补齐，不能继续导入：

```bash
grep -n 'REPLACE_' "$ACCOUNT_SQL"
```

无匹配时 grep 返回 1 是预期结果。核对库名、三个账号名和密码均正确，确认目标数据库尚不存在，再执行导入（提示输入第 5 节设置的 MySQL root 密码）：

```bash
mysql -u root -p < "$ACCOUNT_SQL"
```

必须无 SQL 错误才进入第 9 节。若中途失败，先核对哪些库和账号已创建，不反复整份导入，也不删库重试。成功后从密码管理器填写下一节配置，删除这份含明文密码的中间文件：

```bash
rm -- "$ACCOUNT_SQL"
unset ACCOUNT_SQL
```

## 9. 填写应用环境文件

```bash
for f in runtime.env migration.env maintenance.env backup.cnf; do
  install -m 0600 "$PKG/templates/$f.example" "$BASE/config/$f"
done
```

使用编辑器一次性填写四个文件：runtime.env（运行账户密码、数据库、正式 Origin、可选 SMTP）、migration.env（迁移账户密码、同主机/端口/库）、maintenance.env（DATABASE、BRANCH）、backup.cnf（备份账户密码）。不要使用未替换的 REPLACE 占位符。所有文件采用 LF；runtime/migration/maintenance.env 同时作为 Bash 和 systemd 环境文件的简单 KEY=value 子集使用；复杂 SMTP URL 等值要正确 URI 编码、用两者均兼容的引号，禁止可执行 shell 内容。默认 SMTP 留空；配置后测试真实投递。迁移账号与运行账号目标一致。

```bash
mysql --defaults-file=$BASE/config/backup.cnf -e 'SELECT CURRENT_USER(), VERSION();'
stat -c '%a %U %n' $BASE/config/*
```

不要打印 runtime.env 的真实值。三个 DB 用户区分权限但同一个 OS 用户可读取全部配置，不等于进程级凭据隔离。生产建议后续拆分职责。备份含配置密码必须加密离机保存。


账号与口令、库目标及文件权限全部核对后，再进行首次发布。

### 9.1 先区分应用邮件与运维告警

两套邮件配置相互独立；填写其中一套不会自动启用另一套。

| 项目 | 应用咨询邮件 | 运维故障告警 |
| --- | --- | --- |
| 用途 | 新咨询转发、后台邮件回复、分派通知 | 服务失败、备份失败、容量或证书巡检失败 |
| 发送程序 | 应用内 Nodemailer 邮件队列 | 独立 msmtp + systemd 告警单元 |
| 认证配置 | /srv/$SITE/config/runtime.env 的 NUXT_INQUIRY_SMTP_URL | /etc/$SITE/alert.msmtprc |
| 发件/收件配置 | 后台“咨询设置”中的统一发件地址、默认转发邮箱、回信与路由设置 | /etc/$SITE/alert.env 的 ALERT_FROM / ALERT_TO；msmtprc 的 from 与 ALERT_FROM 一致 |
| 权限 | runtime.env 为部署账号所有、0600，由 systemd 注入运行进程 | 两个告警配置均 root:root、0600 |
| 启用步骤 | 本节填写传输，再配置后台功能并验证收件 | 第 12.4 节安装、填真实 SMTP、验证收件后启用告警链路 |

多站点分别配置自己的文件和负责人；即使服务商允许共用发信账号，也必须分别核对获准的发件身份与收件地址，防止站点邮件或故障通知发错团队。运维告警独立于应用及其数据库，但整机断网仍需外部监测发现。

### 9.2 可选应用 SMTP 怎么填写

暂时不启用外部咨询邮件时，保留空值，不填示例服务器或虚假密码：

```bash
NUXT_INQUIRY_SMTP_URL=
```

启用前，从邮箱服务商取得 SMTP 主机名、端口、登录账号以及 SMTP 授权码/应用专用密码。当前项目使用用户名与密码型认证；服务商要求授权码时使用授权码，不填网页登录密码，也不把 OAuth-only 登录当成同一种配置。

编辑本站 `$BASE/config/runtime.env`，按服务商要求选择下面一种；示例中的账号、ENCODED_AUTH_CODE 和主机都要替换，只保留一条配置：

```bash
# 465：建立连接时直接使用 TLS。
NUXT_INQUIRY_SMTP_URL='smtps://mail%40example.com:ENCODED_AUTH_CODE@smtp.example.com:465'
```

```bash
# 587：连接后强制通过 STARTTLS 升级加密。
NUXT_INQUIRY_SMTP_URL='smtp://mail%40example.com:ENCODED_AUTH_CODE@smtp.example.com:587'
```

`mail%40example.com` 是登录账号 mail@example.com 的 URL 编码形式；ENCODED_AUTH_CODE 是单独编码后的授权码。只编码账号与授权码，不编码整条 URL。比如示例授权码 `abc@12#` 编码为 `abc%4012%23`；@ → %40、# → %23、: → %3A、/ → %2F、? → %3F、% → %25、& → %26、+ → %2B，空格、引号等也需编码。使用本地 URL 编码工具处理实际值；保持外层单引号和 LF，不把密码写进 shell 命令历史或提交到仓库。

当前应用要求 smtp:// 或 smtps://、非空账号/密码及有效端口；不接受查询参数、#片段或额外路径，因此不要追加 `?secure=true`、`?pool=true` 等参数。无效配置会被视为传输未配置，不能以“服务仍 active”判断发信已启用。smtp:// 在本项目中强制 STARTTLS，不提供降级明文或关闭证书校验的填写方式。协议与端口含义见 [Nodemailer SMTP 说明](https://nodemailer.com/smtp)。

SMTP URL 只配置登录和传输，不包含业务邮件的 From、To 或 Reply-To。应用安装后登录后台“咨询设置”，填写：

- **统一发件地址**：例如 mail@example.com，使用 SMTP 账号获准发送的邮箱身份。
- **默认转发邮箱**：团队接收新咨询的邮箱；如按咨询类型分流，再填写各类型的团队邮箱。
- **统一回信邮箱（也作兜底）**：接收客户回信的工作邮箱；按需选择类型团队或负责人回信路由。
- 按实际需要启用“自动转发新咨询”“允许从后台直接回复”“分派或转派时提醒新负责人”；只填写 SMTP 不会替你打开这些开关，后台操作还受角色权限控制。

首次部署在第 10 节启动时读取配置。已经运行的站点修改 runtime.env 后，只重启本站应用，不需要重建、重新初始化数据库或重启其他站点：

```bash
chmod 0600 "$BASE/config/runtime.env"
sudo systemctl restart "${SITE}.service"
```

完成第 11 节 HTTPS 后，用自己控制的测试邮箱验证已启用的咨询转发/后台回复功能，检查后台邮件记录和实际收件；SMTP 接受或记录 sent 不等于最终进入收件箱。queued/sending 不是完成，failed 按服务商错误排查，uncertain 先核对邮箱及服务商记录再决定是否人工重试，避免重复投递。若站点联系表单尚为演示表单，要先确认已经接入咨询提交接口，不能仅点前台提交按钮就认定触发了邮件。SMTP 只负责发送，不会替项目接入邮箱收信同步。

## 10. 安装应用服务并首次发布

```bash
sudo install -m 0644 "$PKG/systemd/${SITE}.service" "/etc/systemd/system/${SITE}.service"
sudo systemctl daemon-reload
"$BASE/scripts/first-release.sh"
```

在交互终端执行，不通过 tee 或重定向包裹。脚本从 BASE/app 获取提交，构建独立 release，再依次执行 db:init、db:site、数据库检查、搜索索引、current 切换和启动检查。数据库名需要确认，后台 Root 初始密码交互输入；它与 MySQL root 密码不同。不要填充生产样例数据，也不要用 db:site 覆盖已维护的站点内容。

成功标准：current、release-info 和进程 cwd 对应同一版本；应用 active、回环页面返回 200、数据库检查通过。失败按[运维指南](运维指南.md)中的首次发布续做流程处理，不删库重来。

### 10.1 公网分离部署账号与运行账号

本地学习环境可跳过本小节。公网在开放 Nginx 前执行：`$SITE` 是交互部署管理员，`${SITE}-app` 只运行应用和 Worker，不能读取部署私钥、迁移凭据或备份。数据库仍使用第 8 节的受限运行账户。运行进程必然持有自己的数据库及 SMTP 配置，不能通过文件权限消除这部分访问。

以下用于本文新装、尚未接入业务的站点；已有业务先备份并安排维护窗口。使用本版本生成的 common.sh、build-release.sh，不能混用旧脚本。确认没有部署/备份正在执行后：

```bash
APP_USER="${SITE}-app"
sudo systemctl stop "${SITE}-backup.timer" 2>/dev/null || true
systemctl is-active "${SITE}-backup.service" # active 时等待结束，不执行下面的停机改权限
sudo useradd --system --gid "$SITE" --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin "$APP_USER"
sudo systemctl stop "${SITE}.service"
# 新建用户不加入 sudo 组；不把部署账号的 home 或配置目录开放给运行用户。
chmod 0750 "$BASE" "$BASE/releases"
chmod 0700 "$HOME/.ssh" "$BASE/config" "$BASE/backups"
chmod 0600 "$BASE/config/"*
chmod -R g+rX,g-w,o-rwx "$BASE/releases"
sudo chown -R "$APP_USER:$SITE" "$BASE/media" "$BASE/.data" "$BASE/search"
sudo chmod -R u+rwX,g+rwX,o-rwx "$BASE/media" "$BASE/.data" "$BASE/search"
sudo find "$BASE/media" "$BASE/.data" "$BASE/search" -type d -exec chmod g+s {} +
printf 'APP_USER=%s\n' "$APP_USER" >> "$BASE/config/maintenance.env"
sudo install -d -o root -g root -m 0755 "/usr/local/libexec/$SITE"
sudo install -o root -g root -m 0755 "$PKG/scripts/runtime-cwd.sh" "/usr/local/libexec/$SITE/runtime-cwd.sh"
sudo visudo -cf "$PKG/templates/${SITE}-runtime-cwd"
sudo install -o root -g root -m 0440 "$PKG/templates/${SITE}-runtime-cwd" "/etc/sudoers.d/${SITE}-runtime-cwd"
sudo visudo -cf "/etc/sudoers.d/${SITE}-runtime-cwd"
sudo visudo -c
sudo install -d -o root -g root -m 0755 "/etc/systemd/system/${SITE}.service.d"
printf '[Service]\nUser=%s\nGroup=%s\n' "$APP_USER" "$SITE" | sudo tee "/etc/systemd/system/${SITE}.service.d/runtime-user.conf" >/dev/null
sudo systemctl daemon-reload
sudo systemctl start "${SITE}.service"
bash -c 'source "$1/scripts/common.sh"; assert_running "$(active_release)"' _ "$BASE"
sudo -u "$APP_USER" test ! -r "$BASE/config/migration.env"
sudo -u "$APP_USER" test ! -r "$HOME/.ssh/${SITE}_deploy"
sudo -u "$APP_USER" test ! -w "$BASE/current/.output/server/index.mjs"
sudo -u "$APP_USER" test -w "$BASE/media"
systemctl show "${SITE}.service" -p User -p Group -p MainPID
```

本小节按首次执行编写，用户已存在时先核对身份，不重复 useradd 或追加 APP_USER。三项否定权限检查及媒体可写检查应退出 0；assert_running 应通过，页面返回 200。sudoers 只允许部署者以运行用户执行固定、root 所有且拒绝参数的 cwd 检查程序，兼容 sudo 与 sudo-rs，不授予运行用户 sudo。systemd 由 PID 1 读取 runtime.env 再注入进程，运行用户无需读取配置文件。

此后新 release 会给予站点组只读权限；持久目录保留运行用户属主及站点组访问，备份仍由部署账号执行。恢复文件时必须恢复同样的属主/组；日后移除运行账号分离配置时，要同时处理 maintenance.env、systemd drop-in、sudoers 与文件权限。完成第 12 节后恢复备份 timer，不在本节启动尚未安装的任务。

## 11. HTTPS 和 Nginx

### 11.1 本地证书（本地部署执行）

仅部署者的 Windows 本机需要管理员编辑 C:\Windows\System32\drivers\etc\hosts，将第 2.1 节实际桥接地址 VM_IP 指向 DOMAIN 与 WWW。其他局域网设备直接使用 HTTP IP，不配置 hosts 或证书。Studwell 示例为：

```text
192.168.1.50 studwell.test
192.168.1.50 www.studwell.test
```

修改后执行 ipconfig /flushdns。自定义站点名称时修改对应域名。

在 Windows 安装 mkcert 并运行 `mkcert -install`，为实际测试域名签发证书。例如 SITE=studwell 时签发 studwell.test 和 www.studwell.test；SITE=acme 时签发 acme.test 和 www.acme.test，文件名也使用对应域名。这里只有浏览器信任和 mkcert 在 Windows 操作，站点工具的改名在 Linux 完成。

只 scp 叶证书与私钥到 Linux 站点账号的 home；CA 私钥始终留在 Windows。例如在 Windows 安装并信任 mkcert 后执行（替换站点名和 VM 地址）：

```powershell
$site = 'studwell'
$domain = "$site.test"
mkcert -cert-file "$domain.pem" -key-file "$domain-key.pem" "$domain" "www.$domain"
scp "$domain.pem" "$domain-key.pem" "${site}@192.168.1.50:~/"
```

然后回到 Linux 站点账号会话：

```bash
# SITE、BASE、PKG 沿用前文；重新登录需先恢复这些变量
# DOMAIN 沿用第 1 节选择的本地域名
WWW="www.$DOMAIN"
LISTEN='' # 单桥接网卡；监听 IPv4，由 UFW 限定允许的内网来源
sudo install -d -m 0700 "/etc/nginx/ssl/$SITE"
sudo install -m 0644 "$HOME/$DOMAIN.pem" "/etc/nginx/ssl/$SITE/$DOMAIN.pem"
sudo install -m 0600 "$HOME/$DOMAIN-key.pem" "/etc/nginx/ssl/$SITE/$DOMAIN-key.pem"
CERT="/etc/nginx/ssl/$SITE/$DOMAIN.pem"
KEY="/etc/nginx/ssl/$SITE/$DOMAIN-key.pem"
```


### 11.2 公网证书（公网部署执行）

**同机已有站点时，使用第 1.2 节的临时 HTTP vhost + webroot 流程；不执行本节的 stop nginx / standalone 命令。** 以下 standalone 只适用于空白服务器。

不要使用 mkcert。先确认公网 DNS A（及已实际可用的 AAAA）以及安全组 80/443 通畅。按 https://certbot.eff.org/instructions 核对目标 Ubuntu 支持的安装方式。下文统一采用 snap 版 Certbot；若已装 apt 版，先按官方说明处理，不能混装。空白服务器先补齐 snapd，再等待初始化完成并安装 Certbot：

```bash
sudo apt install snapd
sudo systemctl enable --now snapd.socket
sudo snap wait system seed.loaded
sudo snap install --classic certbot
sudo /snap/bin/certbot --version
```

若目标系统不支持 snap，停止此分支，按官方说明选用支持的安装方式，并同步替换下文所有 Certbot 可执行路径。这里采用 standalone 首次 HTTP-01 签发；仅在新机且 80 无其他业务时短暂停止 Nginx。DOMAIN 必须是第 1 节填写的真实域名，www 若不使用需从模板去掉对应 server 并调整 SAN。

```bash
# DOMAIN 沿用第 1 节填写的正式域名
WWW="www.$DOMAIN"
LISTEN=''
sudo systemctl stop nginx
sudo /snap/bin/certbot certonly --standalone --dry-run --cert-name "$DOMAIN" -d "$DOMAIN" -d "$WWW"
sudo /snap/bin/certbot certonly --standalone --cert-name "$DOMAIN" -d "$DOMAIN" -d "$WWW"
CERT="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"
KEY="/etc/letsencrypt/live/$DOMAIN/privkey.pem"
```

dry-run 使用测试 CA 检查挑战，不保存正式证书；测试失败先排查 DNS、安全组和端口，不反复消耗正式签发额度。任一步失败停止后续操作。正式续期改用下文 webroot，避免每次停 Nginx；需支持 reconfigure 的 Certbot。80 无法公开时不能照抄 HTTP-01，改按所用 DNS 提供商的官方插件流程设置 DNS-01，API token 仅 root 可读。[Certbot 安装说明](https://certbot.eff.org/instructions?ws=nginx&os=snap)、[HTTP-01 条件](https://letsencrypt.org/docs/challenge-types/)供核对。
### 11.3 安装最终 Nginx 配置（两环境共用）

同机新增站点遵守第 1.2 节：只安装本站文件，已有本站链接不重复创建，不删除已有 default，不执行 restart，nginx -t 通过后 reload 并逐站验证。下方首次接管默认站点的操作只适用于空白服务器。

当前会话应已定义 SITE、BASE、PKG、DOMAIN、WWW、LISTEN、CERT、KEY。PKG 指向 BASE/deploy-tools。

本地模板含四个 server：IP HTTP 预览、域名 HTTP 重定向、www HTTPS 重定向、主站 HTTPS。IP 预览转发公开页面，但拒绝 /admin 和 /api/admin；域名路径仍使用 HTTPS。公网模板只有后三个 server，不启用 IP HTTP 预览。校验输入为可信域名、监听前缀和证书绝对路径。使用 Nginx >=1.25.1 的 `http2 on;`，旧版先按版本选择 `listen ... ssl http2;`，不安装未受支持的软件包。模板的 200m 上传限制需根据应用实际规则核验。

```bash
if [ "$MODE" = production ]; then
  TEMPLATE=nginx-site-production.template
  sudo install -d -m 0755 /var/www/acme
else
  TEMPLATE=nginx-site.template
fi
nginx -v
sudo test -r "$CERT" && sudo test -r "$KEY"
sed -e "s|@LISTEN@|$LISTEN|g" -e "s|@DOMAIN@|$DOMAIN|g" \
    -e "s|@WWW@|$WWW|g" -e "s|@CERT@|$CERT|g" -e "s|@KEY@|$KEY|g" \
    "$PKG/templates/$TEMPLATE" > /tmp/${SITE}.nginx
```

公网 webroot 续期需要 HTTP server 使用 `location ^~ /.well-known/acme-challenge/ { root /var/www/acme; }` 和 `location / { return 301 https://正式域名$request_uri; }`，不能保留 server 级 return；上述 production 分支已选择包含这些设置的模板，并创建验证目录。

```bash
sudo install -m 0644 /tmp/${SITE}.nginx /etc/nginx/sites-available/${SITE}
sudo ln -s /etc/nginx/sites-available/${SITE} /etc/nginx/sites-enabled/${SITE}
# 仅空白服务器删除发行版默认站点链接
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl enable nginx
sudo systemctl restart nginx
sudo ss -lntp
```

本节是空白服务器首次接管默认站点，使用 restart 重新建立监听套接字。尤其从默认 `0.0.0.0:80` 改为本地指定 IP 时，reload 可能只成功发送信号，实际重载却因旧套接字占用而失败；此时服务仍为 active，不能据此判定成功。确认预期地址的 80/443 已监听，并从外部客户端验证 TLS、主站和 www 跳转后再进入第 12 节。后续同一监听配置下的常规更新及证书续期仍使用校验后 reload。

例如，在已信任本地 mkcert CA 的 Windows 管理机执行下列命令；公网部署也可用同样命令验证正式域名。DOMAIN 和路径需与本次部署一致，若 /en 已停用则改成 HEALTH_PATH 对应页面。其他管理机可使用其系统 curl 和受信 CA 完成等价检查，不关闭证书校验：

```powershell
$domain = 'studwell.test' # 换成本次 DOMAIN；公网填写正式域名
curl.exe --noproxy "*" --ssl-revoke-best-effort -f -sS -o NUL -w "HTTP %{http_code}\n" "https://$domain/en"
curl.exe --noproxy "*" --ssl-revoke-best-effort -f -sS -o NUL -w "HTTP %{http_code}\n" "https://www.$domain/en"
```

主站应返回 200，www 应返回 301 并跳转到主站。连接或证书验证失败时暂停后续步骤，检查 `sudo journalctl -u nginx`、Nginx 错误日志、监听地址、DNS/hosts 和证书；不要只反复执行 reload。

本地桥接模式还需从局域网设备直接打开 `http://VM_IP/en`，应返回页面且不跳到域名，不要求安装证书或修改 hosts。可先在部署者本机用纯 IP 请求验证服务器行为，再用另一台物理设备确认网络互通；没有第二台设备的实际访问结果时，不声称已完成多设备实测。Windows 示例：

```powershell
$vmIp = '192.168.1.50' # 实际桥接地址
$previewPort = 80 # 本站 PREVIEW_PORT；例如第二站改为 8082
curl.exe --noproxy "*" -f -sS -o NUL -w "IP HTTP %{http_code}\n" "http://${vmIp}:$previewPort/en"
curl.exe --noproxy "*" -sS -o NUL -w "IP admin %{http_code}\n" "http://${vmIp}:$previewPort/admin"
```

前者应为 200，后者应为 403。其他设备使用 HTTP IP 是预览入口，不作为受信任 HTTPS 或后台登录的替代。

公网续期按下一小节完成，不跳过。不得关闭 TLS 校验；HSTS 应待所有正式域名 HTTPS 稳定后再评估开启。未配置 CDN 时保持可信代理为 127.0.0.1；新增 CDN/LB 要重新设计来源 IP 信任链，不能盲信 X-Forwarded-For。


### 11.4 公网续期 hook

公网在最终 Nginx 配置已生效后执行。先在服务器创建临时验证文件：

```bash
PROBE="deploy-check-$(openssl rand -hex 8)"
sudo install -d -m 0755 /var/www/acme/.well-known/acme-challenge
printf '%s\n' "$PROBE" | sudo tee "/var/www/acme/.well-known/acme-challenge/$PROBE" >/dev/null
```

在服务器以外的网络，对主域名和 www 分别请求 `http://域名/.well-known/acme-challenge/上面的PROBE值`，应直接返回该值。仅本机 curl 或 hosts 强制解析不证明公网 ACME 可达。验证后回服务器继续；模板中的 nginx/systemctl 路径须适用：

```bash
sudo rm -- "/var/www/acme/.well-known/acme-challenge/$PROBE"
sudo /snap/bin/certbot reconfigure --cert-name "$DOMAIN" --webroot -w /var/www/acme
sudo install -d -o root -g root -m 0755 /etc/letsencrypt/renewal-hooks/deploy
sudo install -o root -g root -m 0750 "$PKG/templates/certbot-deploy-hook.sh" /etc/letsencrypt/renewal-hooks/deploy/${SITE}-nginx
sudo /etc/letsencrypt/renewal-hooks/deploy/${SITE}-nginx
sudo /snap/bin/certbot renew --dry-run
systemctl list-timers --all --no-pager | grep -i certbot
```

dry-run 不一定执行 deploy hook，因此先独立验证 hook。检查域名能通过 HTTP 读取 webroot challenge 文件；不能只凭 timer 存在判断成功。续期失败保留错误与当前证书，不删除证书目录。完成后继续第 12、13 节。

### 11.5 本地可选：单网卡多 IP，让各站都通过 IP 的 80 端口访问

本节用于已经按第 11.3 节正常运行的多个站点，且网卡由 NetworkManager 管理。以下均是通用示例，必须替换地址、网卡和 SITE；不用于自动选取公网 IP，也不是改名或首次发布命令。网络由 networkd 管理时，不安装本节的 NetworkManager dispatcher。

**第一步，规划地址与检查前提。** 主站继续用原主 IP，给后续站点各分配一个不同的附加 IP。优先使用网络管理员预留、或位于已确认 DHCP 地址池之外的地址，同时确认主 IP 的长期稳定性。没有 DHCP 范围/预留信息时，只能在明确接受临时试用的前提下探测并试用，不能把“暂时不回应”当成永久无冲突。

在需要附加 IP 的站点部署账号中，沿用 SITE、BASE、PKG，并填写规划值。原主连接应已正常，不改变其 DHCP/静态地址获取方式、DNS、网关或 MTU，不增加第二条默认路由。若之前已把静态附加地址混进主连接并造成异常，先从自己的变更前备份恢复主连接、确认网络正常，再执行本分支；不要删除不认识的已有地址。

```bash
INTERFACE=ens33              # 实际桥接网卡名
PRIMARY_IP=192.168.1.50      # 现有主地址示例
PREVIEW_IP=192.168.1.60      # 已预留给本站的附加地址示例
PREFIX=24                   # 实际局域网前缀长度，本工具支持 1–30
ip -br -4 addr
ip -4 route
nmcli device status
sudo apt install --no-install-recommends iputils-arping
sudo arping -D -I "$INTERFACE" -c 3 -w 5 "$PREVIEW_IP"
```

ARP DAD 有回应或退出非零时停止，不能配置这个地址。无回应只说明当前未发现冲突，不证明睡眠设备或将来的 DHCP 分配不会使用它。每个附加 IP 必须处于这张网卡直接连接的局域网，并使用实际掩码。新 IP 不需要新增网卡或网关。

**第二步，备份并安装尚未启用的 root 配置。** 本节按首次添加编写；若下列文件已存在，先看运维指南核对已有配置，不覆盖或重复安装。模板必须已经通过第 7 节生成到 PKG。

```bash
for existing in "/etc/$SITE/preview-ip.env" "/usr/local/libexec/$SITE/ensure-preview-ip.sh" "/etc/systemd/system/${SITE}-preview-ip.service" "/etc/NetworkManager/dispatcher.d/90-${SITE}-preview-ip" "/etc/systemd/system/nginx.service.d/${SITE}-preview-ip.conf"; do
  if sudo test -e "$existing" || sudo test -L "$existing"; then
    echo "已有配置：$existing，停止并核对。" >&2
    exit 1
  fi
done
RECOVERY="/root/preview-ip-${SITE}-$(date +%Y%m%d-%H%M%S)"
sudo install -d -o root -g root -m 0700 "$RECOVERY"
sudo cp -a /etc/netplan "$RECOVERY/netplan-before"
sudo cp -p "/etc/nginx/sites-available/$SITE" "$RECOVERY/nginx-before.conf"
sudo install -d -o root -g root -m 0750 "/etc/$SITE"
sudo install -d -o root -g root -m 0755 "/usr/local/libexec/$SITE" /etc/NetworkManager/dispatcher.d /etc/systemd/system/nginx.service.d
sudo install -o root -g root -m 0600 "$PKG/templates/preview-ip.env.example" "/etc/$SITE/preview-ip.env"
sudoedit "/etc/$SITE/preview-ip.env"
```

在 preview-ip.env 中填写与第一步完全一致的 INTERFACE、PRIMARY_IP、PREVIEW_IP、PREFIX。它不读取当前 shell 的变量，源模板的示例值不会替你变成实际网段。配置归 root 所有且为 0600，防止网络配置被部署/运行账号改写；不要把 root 单元指向 /srv/$SITE/scripts 下部署者可修改的程序。

```bash
sudo bash -c 'config=$1; shift; [[ $(stat -c "%u:%a" "$config") == 0:600 ]] || exit 1; source "$config"; [[ "$INTERFACE" == "$1" && "$PRIMARY_IP" == "$2" && "$PREVIEW_IP" == "$3" && "$PREFIX" == "$4" ]]' _ "/etc/$SITE/preview-ip.env" "$INTERFACE" "$PRIMARY_IP" "$PREVIEW_IP" "$PREFIX" || { echo '私有配置与本次规划不一致，停止。' >&2; exit 1; }
```

服务在 network-online.target 后确保附加 IP 存在；dispatcher 在本站网卡 up、dhcp4-change、reapply 时检查 NetworkManager 状态，仅在 GENERAL.STATE 为 100（已连接）时补回丢失的地址；初次 DHCP 通知发生在连接完成前时直接跳过，由后续 up 事件或服务处理。helper 添加地址时使用长度受限的接口别名标签。两者用同一把站点锁避免并发添加。helper 先检查已有地址，再做 ARP 冲突探测，发现冲突则失败退出；Nginx 使用 Wants/After 等待任务结束，不因可选附加地址失败而禁止其他站点启动。不要关闭 NetworkManager-wait-online 来掩盖主连接一直处于 getting IP configuration 的问题。

dispatcher 的事件和文件权限要求见 [NetworkManager 官方说明](https://networkmanager.dev/docs/api/latest/NetworkManager-dispatcher.html)。

**第三步，先准备自动回退，再启用地址。** 以下生成 root 所有的回退脚本，只撤销本节新建的文件和本站 Nginx 改动；Netplan 仅备份供排查，本节不修改它。记录 RECOVERY 路径和 ROLLBACK_UNIT；新会话应恢复原值，不重新生成一个空备份目录。

```bash
ROLLBACK_UNIT="${SITE}-preview-ip-rollback-$(date +%Y%m%d%H%M%S)"
{
  printf '#!/usr/bin/env bash\nset -Eeuo pipefail\n'
  printf 'SITE=%q\nINTERFACE=%q\nPREVIEW_IP=%q\nPREFIX=%q\nRECOVERY=%q\nROLLBACK_UNIT=%q\n' "$SITE" "$INTERFACE" "$PREVIEW_IP" "$PREFIX" "$RECOVERY" "$ROLLBACK_UNIT"
  cat <<'ROLLBACK'
systemctl stop "${ROLLBACK_UNIT}.timer" 2>/dev/null || true
rm -f "/etc/NetworkManager/dispatcher.d/90-${SITE}-preview-ip"
systemctl disable --now "${SITE}-preview-ip.service" 2>/dev/null || true
rm -f "/etc/systemd/system/${SITE}-preview-ip.service" "/etc/systemd/system/nginx.service.d/${SITE}-preview-ip.conf"
systemctl daemon-reload
owned="/run/${SITE}-preview-ip.owned"
if [[ -f "$owned" ]]; then
  read -r owner_interface owner_cidr < "$owned"
  if [[ "$owner_interface" == "$INTERFACE" && "$owner_cidr" == "$PREVIEW_IP/$PREFIX" ]]; then
    address_line=$(ip -o -4 addr show dev "$owner_interface" | awk -v cidr="$owner_cidr" '$4 == cidr')
    if [[ " $address_line " == *' dynamic '* ]]; then
      echo '目标地址现由 DHCP 管理，保留地址并人工核对。' >&2
    else
      ip addr del "$owner_cidr" dev "$owner_interface" 2>/dev/null || true
      rm -f "$owned"
    fi
  fi
fi
rm -f "/usr/local/libexec/$SITE/ensure-preview-ip.sh" "/etc/$SITE/preview-ip.env"
cp -p "$RECOVERY/nginx-before.conf" "/etc/nginx/sites-available/$SITE"
nginx -t
systemctl reload nginx
ROLLBACK
} | sudo tee "$RECOVERY/rollback.sh" >/dev/null
sudo chmod 0700 "$RECOVERY/rollback.sh"
sudo bash -n "$RECOVERY/rollback.sh"
sudo systemd-run --unit="$ROLLBACK_UNIT" --on-active=5min /usr/bin/bash "$RECOVERY/rollback.sh"
sudo install -o root -g root -m 0755 "$PKG/scripts/ensure-preview-ip.sh" "/usr/local/libexec/$SITE/ensure-preview-ip.sh"
sudo install -o root -g root -m 0755 "$PKG/templates/${SITE}-preview-ip-dispatcher" "/etc/NetworkManager/dispatcher.d/90-${SITE}-preview-ip"
sudo install -o root -g root -m 0644 "$PKG/systemd/${SITE}-preview-ip.service" "/etc/systemd/system/${SITE}-preview-ip.service"
sudo install -o root -g root -m 0644 "$PKG/templates/nginx-${SITE}-preview-ip.conf" "/etc/systemd/system/nginx.service.d/${SITE}-preview-ip.conf"
sudo systemd-analyze verify "/etc/systemd/system/${SITE}-preview-ip.service"
sudo systemctl daemon-reload
sudo systemctl enable --now "${SITE}-preview-ip.service"
ip -br -4 addr show dev "$INTERFACE"
ip -4 route
```

新地址应出现，主地址和原默认路由保持可用。失败、失联或未在五分钟内确认，回退任务会撤销本节安装；也可在保留的管理会话手动执行 `sudo bash "$RECOVERY/rollback.sh"`。回退只移除 helper 留下所有权标记且与本次配置相符、当前不由 DHCP 管理的地址，不擅自删除原已存在的手工地址；这类地址应由其原配置管理者处理。dispatcher 安装后的网络事件也可能先添加地址，因此任何失败均按回退流程处理，不直接删除整个 /etc/netplan。自动回退发生后停止当前安装/编辑，不再保存已经失效的候选配置，先核对恢复状态。

**第四步，让 Nginx 按请求中的 IP 分流。** 在本站 `/etc/nginx/sites-available/$SITE` 的第一个“IP 预览”server 中，保留旧的预览端口，增加 `listen 80;`，并将这个 server 的 `server_name _;` 改为本站附加 IP。下面只展示需要修改的开头，不是完整配置；现有 /admin、/api/admin 的 403 规则、proxy_pass、代理头和上传限制全部保留。两站原有域名 server 继续共用通配地址的 80/443，不改它们的 server_name、证书或 HTTPS 跳转。

```nginx
server {
    listen 8082 default_server;  # 本站原 PREVIEW_PORT，保留兼容
    listen 80;                 # 不加第二个 default_server
    server_name 192.168.1.60;   # 改为实际 PREVIEW_IP
    # 后续现有 location / 及后台阻止规则保持原样……
}
```

不要把这里写成 `listen 附加IP:80`，以免开机时地址尚未添加就发生绑定失败；本方案使用通配监听与 server_name 的 IP 字面值匹配。[Nginx 请求分流说明](https://nginx.org/en/docs/http/request_processing.html)。浏览器访问附加 IP 时会带上相应 Host，从而进入本站；这是 HTTP 路由，不是网卡级安全隔离。原主 IP 的 default_server 仍由第一站持有，不能给每站都添加 `listen 80 default_server`。

```bash
sudoedit "/etc/nginx/sites-available/$SITE"
sudo nginx -t
sudo systemctl reload nginx
sudo ufw status verbose
```

已有“局域网来源 → 本网卡任意目标的 80/443”规则时，无需新增规则；若原规则限制了目的 IP，只按第 3.2 节原则增加 PREVIEW_IP 的 80，仍限定实际局域网来源。不要开放 Node APP_PORT 或 MySQL 3306，也不把预览入口开放到公网。先保留旧预览端口及对应防火墙规则作兼容入口，后续确认无需兼容时再单独收敛。

**第五步，从外部验证、确认提交，再检查重启。** 在同一局域网的管理机浏览器或 curl 中，分别验证主站 `http://主IP/en`、新站 `http://附加IP/en`、旧 `http://主IP:预览端口/en`，应为各自正确内容；主/附加 IP 的后台预览都应返回 403。再验证各 HTTPS 域名、www 和 HTTP 域名跳转；这些域名仍可解析到原主 IP，无需因新增 IP 改 hosts 或重签证书。不要用 `https://附加IP` 代替正式域名的 TLS 验证。

外部验证全部通过后，在原服务器会话中取消自动回退；未通过先执行回退，不继续重启：

```bash
sudo systemctl stop "${ROLLBACK_UNIT}.timer"
systemctl is-active "${SITE}-preview-ip.service"
systemctl is-enabled "${SITE}-preview-ip.service"
```

随后统一安排整机维护窗口，重启一次；这会短暂影响同机所有站点。重新连接后检查下列项目，并再次从外部验证全部网站。应看到网卡正常 connected、主/附加 IP 都在、NetworkManager-wait-online 的 Result=success、Nginx 与应用 active；若网络一直等待 IP 配置或 Nginx 仅在超时后启动，先排查网络依赖并回退，不把“等一分钟后能打开”当成正常验收。

```bash
ip -br -4 addr
ip -4 route
nmcli device status
systemctl show NetworkManager-wait-online.service -p Result -p ExecMainStatus
systemctl is-active nginx mysql "${SITE}.service" "${SITE}-preview-ip.service"
"$BASE/scripts/status.sh"
systemctl list-timers --all --no-pager --full
```

本方案不改变应用、数据库或备份配置。保留各站 timer 的启用状态与错峰时间，逐站验证；一个附加 IP 故障不应触发覆盖数据库或重装应用。不要仅因临时探测成功就声称地址已被永久预留，长期使用仍应完成网络侧的地址规划。

## 12. 定时备份、日志容量与告警

### 12.1 安装定时备份

```bash
sudo install -m 0440 "$PKG/templates/${SITE}-maintenance" /etc/sudoers.d/${SITE}-maintenance
sudo visudo -cf /etc/sudoers.d/${SITE}-maintenance
sudo visudo -c
sudo -l
sudo install -m 0644 "$PKG/systemd/${SITE}-backup-only.service" /etc/systemd/system/${SITE}-backup.service
sudo install -m 0644 "$PKG/systemd/${SITE}-backup.timer" /etc/systemd/system/${SITE}-backup.timer
sudo systemd-analyze verify /etc/systemd/system/{${SITE}.service,${SITE}-backup.service,${SITE}-backup.timer}
sudo systemctl daemon-reload
sudo -k
$BASE/scripts/backup.sh
$BASE/scripts/cleanup.sh --dry-run
```

确认备份校验通过、服务 HTTP 200。cleanup 的预览不删除真实数据。首次部署先保留仅备份版本，手动运行 systemd 任务并检查结果：

```bash
sudo systemctl start "${SITE}-backup.service"
sudo systemctl status "${SITE}-backup.service" --no-pager
systemctl show "${SITE}-backup.service" -p Result -p ExecMainStatus
sudo journalctl -u "${SITE}-backup.service" -n 80 --no-pager
```

这是一次性任务，执行成功后 inactive、status 命令返回 3 是正常状态；应核对 Result=success、ExecMainStatus=0、备份目录完整且校验通过。失败则停止，先排错；成功后启用定时备份：

```bash
sudo systemctl enable --now "${SITE}-backup.timer"
systemctl list-timers "${SITE}-backup.timer" --all
```

至此首次部署的定时备份已完成。自动清理为后续可选操作：在隔离环境验证实际过期目录删除和失败恢复后，才执行下面的切换；未完成验证则跳过此块，继续下一节日志配置，保留仅备份任务：

```bash
sudo systemctl stop "${SITE}-backup.timer"
# 确认没有正在执行的备份，再替换任务；若正在执行，等待完成。
systemctl is-active "${SITE}-backup.service"
sudo install -m 0644 "$PKG/systemd/${SITE}-backup.service" "/etc/systemd/system/${SITE}-backup.service"
sudo systemctl daemon-reload
sudo systemctl start "${SITE}-backup.service"
systemctl show "${SITE}-backup.service" -p Result -p ExecMainStatus
sudo journalctl -u "${SITE}-backup.service" -n 80 --no-pager
```

核对本次备份和清理均成功后，再执行 `sudo systemctl enable --now "${SITE}-backup.timer"`；若失败，保持 timer 停止，先排错，或重新安装 backup-only.service 并按上面的首次启用流程恢复仅备份任务。

Timer 默认每日北京时间 03:00，自定义 BACKUP_TIME 则采用生成时的时间；错过后补执行一次，锁忙退出不重试，备份停机；请按业务窗口调整。脚本以部署账号运行，新增免密码授权只允许 start/stop 应用。公网运行账号已在第 10.1 节分离；部署账号仍为交互管理员，须保护其 SSH 与备份凭据。


### 12.2 日志与容量

Nginx 日志使用 `/var/log/nginx/*.log`，核对发行版 logrotate 规则覆盖这些路径，不重复安装。MySQL 慢日志可选用随附模板；copytruncate 在复制截断之间可能丢少量日志，不适合作为无损审计机制。MySQL 错误日志另行制定轮转；binlog 由 MySQL 管理，不手工删除。

```bash
sudo install -o root -g root -m 0644 "$PKG/templates/logrotate-${SITE}-mysql" /etc/logrotate.d/${SITE}-mysql
sudo logrotate --debug /etc/logrotate.conf
sudo install -d /etc/systemd/journald.conf.d
sudo install -o root -g root -m 0644 "$PKG/templates/journald-${SITE}.conf" /etc/systemd/journald.conf.d/${SITE}.conf
sudo systemctl restart systemd-journald
sudo journalctl --disk-usage
df -h $BASE
df -i $BASE
```

journald 配置影响整机，已有保留策略应先合并。安装前核对模板与目标系统的已有策略。每天检查：最近成功备份时间、离机副本可读性、磁盘与 inode、服务失败、证书有效期。公网需接入实际通知渠道与负责人，通知密钥通过受控配置提供。

锁忙会使本次定时任务失败，不自动重试。确认没有维护进行后，在窗口补执行一次。失败 release、不完整备份不自动清理；保留诊断，确认未被 current 引用后人工处理。cleanup 校验所有完整备份，数据增长后应重新测量维护耗时。

### 12.3 公网离机加密备份：restic + SFTP

本地练习可跳过 12.3–12.4。公网须有独立备份主机或提供同等能力的托管存储。本节提供一种完整方案：backup.sh 先生成同机明文归档，restic 在网站主机加密后上传 SFTP，失败通过下一节告警。不要把同一 VM 的另一个目录当成离机备份。

**第一步，在网站主机，以部署账号生成专用上传密钥。** 复用第 6 节的 Git 密钥没有必要；GitHub 和 2FA 设置不变。

```bash
sudo apt install --no-install-recommends restic
ssh-keygen -t ed25519 -f "$HOME/.ssh/${SITE}_backup" -N '' -C "${SITE}-backup-upload"
chmod 0600 "$HOME/.ssh/${SITE}_backup"
cat "$HOME/.ssh/${SITE}_backup.pub" # 仅复制公钥到备份主机
```

**第二步，在独立备份主机，以该机管理员执行。** SITE 与网站一致；BACKUP_SOURCE_CIDR 是网站服务器的实际公网出口，备份主机安全组/防火墙仅允许它访问此 SFTP 的 SSH 端口，同时保留管理员入口。以下面向全新专用账号，已有同名资源先核对，不能覆盖别的站点。

```bash
SITE=studwell # 改为本次 SITE
STORE_USER="${SITE}-store"
sudo apt install --no-install-recommends openssh-server restic
sudo useradd --system --user-group --home-dir /repo --no-create-home --shell /usr/sbin/nologin "$STORE_USER"
# 公钥认证仍需账号处于可用状态；设置随机口令，且下面禁用密码认证。
printf '%s:%s\n' "$STORE_USER" "$(openssl rand -hex 48)" | sudo chpasswd
sudo install -d -o root -g root -m 0755 /srv/sftp "/srv/sftp/$STORE_USER"
sudo install -d -o "$STORE_USER" -g "$STORE_USER" -m 0700 "/srv/sftp/$STORE_USER/repo"
sudo install -d -o root -g root -m 0755 /etc/ssh/authorized_keys
# 编辑只填网站主机生成的那一行公钥，前缀 restrict；不放入任何私钥。
sudoedit "/etc/ssh/authorized_keys/$STORE_USER"
sudo chown root:root "/etc/ssh/authorized_keys/$STORE_USER"
sudo chmod 0644 "/etc/ssh/authorized_keys/$STORE_USER"
```

公钥文件内容格式为 `restrict ssh-ed25519 AAAA... 上传密钥注释`。将以下配置中的 studwell-store 换成实际账号，保存为 `/etc/ssh/sshd_config.d/60-站点名-sftp.conf`，属主 root、0644。ChrootDirectory 的各级父目录必须归 root 所有且不能被组/其他用户写入。

```text
Match User studwell-store
    ChrootDirectory /srv/sftp/studwell-store
    ForceCommand internal-sftp -d /repo -u 0077
    AuthorizedKeysFile /etc/ssh/authorized_keys/%u
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    AllowTcpForwarding no
    X11Forwarding no
    PermitTTY no
Match all
```

执行 `sudo sshd -t`，通过后 `sudo systemctl reload ssh`，保留原管理员连接并另开连接验证管理登录。检查 `sudo sshd -T -C user="$STORE_USER",host=backup.example.com,addr=网站公网IP` 的 chrootdirectory、forcecommand、authorizedkeysfile 和 passwordauthentication；不要修改原有 GitHub 密钥。

**第三步，回网站主机配置连接和加密。** 从备份主机控制台运行 `sudo ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub` 获得可信指纹。在网站主机 `.ssh/config` 追加下面段落，替换实际主机名与 SITE；保持文件 0600，不覆盖已有 Git 段落。

```text
Host studwell-backup
    HostName backup.example.com
    User studwell-store
    IdentityFile ~/.ssh/studwell_backup
    IdentitiesOnly yes
    StrictHostKeyChecking yes
```

先用 `ssh-keyscan -t ed25519 backup.example.com > "$HOME/.ssh/backup-host.candidate"` 获取候选公钥，运行 `ssh-keygen -lf "$HOME/.ssh/backup-host.candidate"` 与控制台指纹逐字核对，一致后才追加到 known_hosts。keyscan 本身不证明身份。确认 SFTP 能列出 /repo；退出输入 bye：

```bash
cat "$HOME/.ssh/backup-host.candidate" >> "$HOME/.ssh/known_hosts"
chmod 0600 "$HOME/.ssh/known_hosts"
sftp "${SITE}-backup"
# 出现 sftp> 后执行 ls /repo，再 bye；不在普通 Bash 执行这些交互命令。
install -m 0600 "$PKG/templates/restic.env.example" "$BASE/config/restic.env"
openssl rand -hex 32 > "$BASE/config/restic-password"
chmod 0600 "$BASE/config/restic-password"
set -a
source "$BASE/config/restic.env"
set +a
restic init
restic snapshots
"$BASE/scripts/backup.sh"
"$BASE/scripts/offsite-backup.sh"
restic check --read-data
```

restic.env 已由生成器写入 `${SITE}-backup:/repo` 和站点密码文件路径；更改后先核对。init 只用于新仓库，已有仓库直接 snapshots。**生成密码后立即在独立密码保管库留存一份，不能只存在网站服务器。** 密码遗失无法解密；恢复机上的 restic 版本必须支持该仓库格式。[restic SFTP 与密码说明](https://restic.readthedocs.io/en/stable/030_preparing_a_new_repo.html)。

**第四步，先取回，再自动化。** 在有足够空间的 0700 新目录恢复，latest 应核对为刚才产生的预期 snapshot；不要解到当前站点目录：

```bash
RESTORE_ROOT=$(mktemp -d "$HOME/offsite-restore.XXXXXXXX")
restic snapshots --tag "$SITE"
restic restore latest --tag "$SITE" --target "$RESTORE_ROOT"
find "$RESTORE_ROOT" -name SHA256SUMS -print
# 填写 find 返回的实际目录，不能直接照抄 BACKUP_ID
RESTORED="$RESTORE_ROOT/srv/$SITE/backups/BACKUP_ID"
(cd "$RESTORED" && sha256sum -c SHA256SUMS)
```

随后使用该取回副本，按[隔离恢复演练](运维指南.md#隔离恢复演练)验证数据库、媒体、登录、权限、搜索和任务；文件校验通过不等于完成业务恢复。正式上线前至少从独立恢复机使用保管的密码完成一次取回，证明网站服务器丢失后仍可恢复。

自动上传与告警在下一节联动安装。默认每天一次、全量 SQL/压缩媒体会影响耗时与去重率；先测量容量与窗口，上传超时默认 30 分钟，必要时通过 offsite.service 的 drop-in 调整。

**第五步，制定保留与防删除策略。** 网站上传账号不自动执行 prune。由备份主机管理员在独立维护窗口，用其受控密码文件执行以下操作；不可与上传并行，也不要把密码写进命令行：

```bash
# 在备份主机；从独立保管库安全导入相同仓库密码，不生成新密码。
sudo install -d -o root -g root -m 0700 "/etc/${SITE}-backup"
sudoedit "/etc/${SITE}-backup/restic-password"
sudo chown root:root "/etc/${SITE}-backup/restic-password"
sudo chmod 0600 "/etc/${SITE}-backup/restic-password"
export RESTIC_REPOSITORY="/srv/sftp/${SITE}-store/repo"
export RESTIC_PASSWORD_FILE="/etc/${SITE}-backup/restic-password"
sudo --preserve-env=RESTIC_REPOSITORY,RESTIC_PASSWORD_FILE restic forget --tag "$SITE" --group-by host,tags --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --dry-run
# 审查保留清单和恢复演练结果后，才执行实际删除：
sudo --preserve-env=RESTIC_REPOSITORY,RESTIC_PASSWORD_FILE restic forget --tag "$SITE" --group-by host,tags --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune
sudo --preserve-env=RESTIC_REPOSITORY,RESTIC_PASSWORD_FILE restic check
```

按业务调整保留天数。输入路径含每天不同的备份目录，所以必须按 host,tags 分组，否则默认按路径分组可能使旧快照始终保留。[restic 保留规则](https://restic.readthedocs.io/en/stable/060_forget.html)。普通 SFTP 写密钥仍有删除仓库能力；需在存储侧另做由独立管理员控制的快照/不可变副本，并定期验证可恢复，不能把 chroot 或加密称为防勒索保障。

### 12.4 公网告警与外部监测

告警邮件使用独立 msmtp 配置，不依赖应用或数据库。先填真实 SMTP 并手动测试实际收件，再启用任务。配置和 root 执行的程序都安装在 root 管理目录；不能让 root 单元执行部署者可修改的 `$BASE/scripts`，或 source 部署者可写的 env。

```bash
sudo apt install --no-install-recommends msmtp
sudo install -d -o root -g root -m 0750 "/etc/$SITE"
sudo install -d -o root -g root -m 0755 "/usr/local/libexec/$SITE"
sudo install -o root -g root -m 0755 "$PKG/scripts/notify-failure.sh" "$PKG/scripts/monitor.sh" "/usr/local/libexec/$SITE/"
sudo install -o root -g root -m 0600 "$PKG/templates/alert.env.example" "/etc/$SITE/alert.env"
sudo install -o root -g root -m 0600 "$PKG/templates/alert.msmtprc.example" "/etc/$SITE/alert.msmtprc"
sudoedit "/etc/$SITE/alert.env" "/etc/$SITE/alert.msmtprc"
```

alert.env 填裸邮箱地址，不含显示名；alert.msmtprc 填供应商的 host、user、password/应用专用口令、from，发件地址须与 alert.env 相同。默认 587 + STARTTLS 并校验服务器证书；供应商要求 465 时设 port 465、tls_starttls off，仍保持 tls on。不要以关闭 TLS 处理连通性问题。凭据只保存在 root 0600 配置中。

**这是运维告警 SMTP，不读取第 9.2 节的 NUXT_INQUIRY_SMTP_URL。** 在 alert.env 中填写 ALERT_FROM（告警发件地址）和 ALERT_TO（负责人收件地址），保留生成器已填好的 SMTP_CONFIG 绝对路径；例如 SITE=pana 对应 /etc/pana/alert.msmtprc。该收件人由服务器配置决定，不使用后台咨询设置的默认转发邮箱。

下面是 alert.msmtprc 的 587 填写样例，服务器、账号及授权码都须替换，from 必须与 ALERT_FROM 一致且为服务商允许的发件身份：

```text
defaults
auth on
tls on
tls_starttls on
tls_trust_file /etc/ssl/certs/ca-certificates.crt
timeout 15
account default
host smtp.example.com
port 587
from alerts@example.com
user alerts@example.com
password REPLACE_SMTP_AUTH_CODE
```

服务商要求 465 时，只将 port 改为 465、tls_starttls 改为 off，仍保持 tls on。这里 user/password 填原始账号与授权码，不做 URL 编码，也不填 smtp:// 或 smtps:// 整条 URL；与应用 SMTP URL 的编码方式不同。复杂字符的引号按 msmtp 配置语法处理。应用发信账号与告警账号可分别申请和轮换；不要因为网站邮件可用就省略告警收件验证。

msmtp 在每次通知时读取这套文件，修改 SMTP 凭据或 ALERT_TO 无需重启网站；若同时修改 systemd 单元，才执行 daemon-reload。继续下面的 AppArmor 授权和手动告警测试，确认负责人实际收到后再启用后续 OnFailure/巡检链路。维护管理员发出测试告警也应使用自己的受控收件地址。

Ubuntu 安装时如询问 msmtp AppArmor，保持启用。若 `/etc/apparmor.d/usr.bin.msmtp` 存在，需要在其 local 规则中授权该站点的配置文件，然后重新加载；不禁用 AppArmor：

```bash
if [ -f /etc/apparmor.d/usr.bin.msmtp ]; then
  sudo install -d -m 0755 /etc/apparmor.d/local
  printf '/etc/%s/alert.msmtprc r,\n' "$SITE" | sudo tee -a /etc/apparmor.d/local/usr.bin.msmtp >/dev/null
  sudo apparmor_parser -r -T /etc/apparmor.d/usr.bin.msmtp
fi
```

```bash
sudo install -o root -g root -m 0644 "$PKG/systemd/${SITE}-alert@.service" "/etc/systemd/system/${SITE}-alert@.service"
sudo install -o root -g root -m 0644 "$PKG/systemd/${SITE}-offsite.service" "/etc/systemd/system/${SITE}-offsite.service"
sudo systemctl daemon-reload
sudo systemctl start "${SITE}-alert@${SITE}-backup.service.service"
sudo journalctl -u "${SITE}-alert@${SITE}-backup.service.service" -n 30 --no-pager
```

邮件标题含站点/主机/单元名，正文只含状态码，避免把 journal 中的业务或凭据内容发出。上面实例名中的双 .service 是正常的：实例参数本身是 `${SITE}-backup.service`。**确认实际收件且能处理后**，给备份服务添加以下 drop-in：

```bash
sudo install -d -o root -g root -m 0755 "/etc/systemd/system/${SITE}-backup.service.d"
printf '[Unit]\nOnSuccess=%s-offsite.service\nOnFailure=%s-alert@%%n.service\n' "$SITE" "$SITE" | sudo tee "/etc/systemd/system/${SITE}-backup.service.d/offsite-alert.conf" >/dev/null
sudo systemctl daemon-reload
sudo systemctl start "${SITE}-backup.service"
# OnSuccess 另启异步上传；备份 success 不代表上传已经成功，分别检查两者。
systemctl show "${SITE}-backup.service" "${SITE}-offsite.service" -p Id -p ActiveState -p Result -p ExecMainStatus
sudo journalctl -u "${SITE}-offsite.service" -n 50 --no-pager
```

成功后确认 restic snapshots 出现新快照、`$BASE/logs/offsite-success` 已更新。上传失败不删除本地副本；核对网络、存储空间、密钥、密码和锁，修复后手动 `sudo systemctl start "${SITE}-offsite.service"` 补传。锁忙也会失败，不静默视为成功。

配置五分钟巡检，检查服务、磁盘和 inode、最近本地/离机备份、HTTPS 证书校验与剩余 14 天期限：

```bash
sudo install -o root -g root -m 0600 "$PKG/templates/monitor.env.example" "/etc/$SITE/monitor.env"
sudoedit "/etc/$SITE/monitor.env"
# MONITOR_URL 改为真实域名及已公开的 HEALTH_PATH；TLS_DOMAIN 同域名。
# 正式环境 TLS_CONNECT 留空，使用系统 CA，不使用 mkcert 或 --insecure。
sudo install -o root -g root -m 0644 "$PKG/systemd/${SITE}-monitor.service" "$PKG/systemd/${SITE}-monitor.timer" /etc/systemd/system/
sudo systemd-analyze verify "/etc/systemd/system/${SITE}-monitor.service" "/etc/systemd/system/${SITE}-monitor.timer" "/etc/systemd/system/${SITE}-offsite.service" "/etc/systemd/system/${SITE}-alert@.service"
sudo systemctl daemon-reload
sudo systemctl start "${SITE}-monitor.service"
systemctl show "${SITE}-monitor.service" -p Result -p ExecMainStatus
sudo journalctl -u "${SITE}-monitor.service" -n 50 --no-pager
```

首检通过才执行 `sudo systemctl enable --now "${SITE}-monitor.timer"`。默认备份间隔上限 93600 秒（26 小时）、容量阈值 80%，须配合备份频率和维护窗口调整。巡检持续失败会每五分钟尝试通知；上线后按实际故障处理流程调整频率/聚合，不能忽略告警。

再验证一次真实 OnFailure 链路；只创建短暂失败单元，不停业务：

```bash
sudo systemd-run --unit="${SITE}-alert-review" --property="OnFailure=${SITE}-alert@${SITE}-alert-review.service.service" /usr/bin/false
sudo journalctl -u "${SITE}-alert@${SITE}-alert-review.service.service" -n 30 --no-pager
# 等到邮件实际送达后清除该测试失败状态。
sudo systemctl reset-failed "${SITE}-alert-review.service"
```

整机宕机/断网时本机无法发信。另在独立主机安装同版本 monitor/notify 程序、root 配置及 timer，填正式域名，CHECK_UNITS=''、BACKUP_ROOT=''、OFFSITE_STAMP=''、DISK_PATH=/，TLS_CONNECT 留空；其余 CA/阈值照填。由它独立探测公网 HTTPS 并发信，或使用有实际通知能力的托管外部监测。维护窗口要在外部监测系统设置临时静默，到期自动恢复。另在备份主机核对实际快照新鲜度和仓库容量；网站主机的成功时间戳不能替代存储端检查。

## 13. 从外部客户端完成验收

| 阶段 | 成功标准 | 失败后 |
| --- | --- | --- |
| 网络 | SSH 管理入口可用；各站 APP_PORT 和 3306 仅回环；安全组/UFW 符合环境分支 | 保留控制台，不继续关闭认证或改路由 |
| 运行环境 | runtime:check 通过、MySQL 连接/字符集/账号授权正确 | 停止构建或初始化，修复版本/依赖 |
| 初装 | current、release-info、进程 cwd 一致；DB 就绪；应用/Nginx/MySQL active | 按首次发布阶段续做，不删库 |
| HTTPS | 真实客户端验证证书/SAN/跳转、后台 Cookie/Origin、代理来源头 | 查 DNS/证书/代理，不关闭校验 |
| 媒体 | 构建后上传、原文件、缩放、删除、视频 Range 正常 | 查持久路径、权限与引用 |
| 业务 | 后台首次改密、普通角色隔离、多语言页面、发布/恢复正常 | 保留诊断，停止上线 |
| 任务/搜索 | 手动任务最终成功、有执行记录；搜索清单与语言一致 | 查 Worker 和诊断，202 不算成功 |
| 普通发布/回滚 | 固定提交发布、构建失败不影响旧站、启动失败自动恢复、故障服务恢复入口正常 | 保留失败版本与日志 |
| 迁移发布 | 隔离库预演；备份后迁移成功；迁移后失败不自动启旧代码 | 保持停机，按兼容性与数据恢复方案处理 |
| 备份/恢复 | 备份校验、隔离应用业务恢复成功，离机副本可取回 | 不宣布恢复能力达标 |
| 定时维护 | 自然触发、关机补执行、锁忙和失败可被发现；清理实际分支已演练 | 保持 backup-only，禁用未验证自动删除 |
| 公网补充 | 独立运行账号权限通过；ACME dry-run 与 reload hook；离机副本独立取回；外部探测、OnFailure 邮件实际送达；日志容量策略 | 不宣布公网生产验收通过 |

SMTP 如启用需真实投递测试；未启用明确记录。VM 快照、云快照不代替离机备份。公网容量、并发与恢复目标需按实际业务测量，停机时间与可用性目标应以实际测量和保障方案确定。

正式开放前，在维护窗口重启一次服务器，确认 MySQL、应用、Nginx 自动启动，backup/monitor timer 存在，外部 HTTPS、后台会话、媒体及 Worker 仍正常。将真实业务配置与审核记录保存在受控运维系统，不提交到仓库。上线前检查以下事项，存在失败项先修复：

- 正式库名和四份配置一致；没有样例业务数据；后台 Root 已改密，普通角色不能访问越权功能。
- 云安全组与 UFW 都已检查；SSH 保留控制台恢复渠道；数据库和 Node 未监听公网；只公布实际可用的 A/AAAA。
- HTTPS 的域名、SAN、www 跳转、Origin/Cookie 通过真实外部客户端检查；HTTP challenge 可达，续期 dry-run 及 reload hook 成功。
- 固定提交发布和回滚已验证；持久数据不随 release 切换丢失；迁移发布另有已演练的数据恢复方案。
- 备份可由独立机器解密取回并恢复业务，保管密码可用；本地备份、上传和告警分别验收；负责人明确。
- 外部监测从另一网络按真实 DNS 探测，告警实际送达；已按业务测量容量、并发、备份窗口与恢复时间。

## 附录：改名范围和运行中站点

SITE 在第 1 节决定，工具在第 7 节、拉取仓库后才生成。以下说明需要一起保持一致的标识：

| 项目 | 默认示例 | 改为 acme 时 |
| --- | --- | --- |
| 显示名称 | Studwell / STUDWELL | Acme / ACME |
| Linux 用户/组 | 部署 studwell；公网运行 studwell-app；备份端 studwell-store | 部署 acme；公网运行 acme-app；备份端 acme-store |
| 主机名 | studwell-staging / studwell-production | acme-staging / acme-production |
| 应用根目录 | /srv/studwell | /srv/acme |
| 数据库 | studwell_staging / studwell_production | acme_staging / acme_production |
| 数据库账号 | studwell_app / studwell_migration / studwell_backup | acme_app / acme_migration / acme_backup |
| systemd 文件及引用 | studwell.service、studwell-backup.service、studwell-backup.timer | 全部对应改为 acme；backup-only 的源文件名也需同步 |
| Nginx 站点/日志/缓存区 | studwell、studwell-access.log、STUDWELL_SSL | acme、acme-access.log、ACME_SSL |
| sudoers、SSH 加固、日志模板、续期 hook | 含 studwell 的文件名及内容 | 对应改为 acme，核对安装目标路径 |
| SSH Deploy Key / Host 别名 | studwell_deploy / github-studwell | acme_deploy / github-acme |
| 离机密钥 / SFTP 别名 / 加密仓库 | studwell_backup / studwell-backup / /srv/sftp/studwell-store/repo | acme_backup / acme-backup / /srv/sftp/acme-store/repo |
| root 运维程序与通知配置 | /usr/local/libexec/studwell / /etc/studwell | /usr/local/libexec/acme / /etc/acme；一并核对 AppArmor local 规则 |
| 备份目录前缀 | studwell-YYYYMMDD-HHMMSS | acme-YYYYMMDD-HHMMSS；同时修改 cleanup 匹配规则 |
| 内部维护锁标志 | STUDWELL_DEPLOY_LOCK_HELD | ACME_DEPLOY_LOCK_HELD，所有脚本一致 |
| 本地域名与证书 | studwell.test / www.studwell.test | acme.test / www.acme.test；重新签发包含新域名的证书 |
| 正式域名 / SSH 地址 / Git 仓库 / 分支 | example.com / 示例 IP / YOUR_OWNER/YOUR_REPOSITORY / master | 全部填写实际值，分支与 maintenance.env 一致 |


NUXT_*、DATABASE_MIGRATION_URL 和应用内部 STUDWELL_TASK_* 是运行合同，不对 server/app 源码全局替换。部署名称不会改变网站内容、Logo、语言、SEO 或种子数据，db:site 安装实际源码仓库内的数据。

已运行站点改名涉及用户归属、数据库授权、媒体绝对路径、备份前缀、证书和恢复协调，应先备份并在维护窗口迁移。cleanup 不会自动识别旧名称备份，不能仅改 BASE 或服务名就启动清理。
