# 部署工具

这里保存 Ubuntu 单机部署的脚本、systemd 单元和脱敏模板。运行约束以 [部署与运维](../docs/部署与运维.md) 为准；操作从 [部署指南](../docs/deployment/README.md) 开始。

部署示例统一使用 **Studwell / studwell**。先按[从零部署指南](../docs/deployment/README.md)准备系统环境和 Git 认证，拉取后再生成工具；用户、目录、服务、DB、证书和备份前缀需一起核对。

在 Linux 仓库根目录执行 `bash ops/render-site.sh acme /srv/acme/deploy-tools`，生成改名后的工具和文件名；已有目标目录会拒绝覆盖。先按指南创建用户与 /srv/acme，并用相应账号执行。后续安装只使用该副本。

同机多站先按部署指南第 1.1–1.3 节分配资源。生成时可用 `APP_PORT=3002 PREVIEW_PORT=8082 BACKUP_TIME=03:30:00 bash ops/render-site.sh acme /srv/acme/deploy-tools`；默认 3000 / 80 / 03:00:00。参数同步到运行配置、维护健康检查、Nginx 和备份 timer，域名入口仍共享 80/443，MySQL 仍共享回环 3306。每站配置独立账号、库、凭据、目录、证书、备份与外部监测，公网不开放 IP 预览。

`bash ops/tests/render-site.sh` 验证默认参数、多站端口/备份时间和无效输入，不启动服务或连接数据库；原有隔离运维测试仍执行 `bash ops/tests/run.sh`。

源模板中的 studwell 在 Linux 调用生成器时替换，.example 扩展名保留到安装配置步骤；替换范围和仍需填写的值见部署指南第 7.1 节。应用咨询 SMTP 填服务器 runtime.env 的 NUXT_INQUIRY_SMTP_URL（URL 编码），运维告警填 root 管理的 alert.env / alert.msmtprc（原始账号与授权码）；两者独立，具体填写及验证见第 9.1–9.2、12.4 节。

单网卡多 IP 是可选局域网预览分支，执行顺序见第 1.4、11.5 节。附加地址使用 root 所有的 ensure-preview-ip.sh、preview-ip.env、preview-ip 服务和 NetworkManager dispatcher；Nginx 通过 IP 字面值 server_name 分流，域名 HTTPS 和旧端口可保留。源模板不含实际服务器地址，应先替换通用示例；不修改主连接的地址获取方式、DNS 或默认网关。

`sudo bash ops/tests/preview-ip.sh` 在隔离目录中用 mock 检查地址添加、冲突、权限、掩码及并发；root 只用于配置文件属主检查，不执行真实网卡操作。普通发布测试仍无需 root。root 程序应审查后安装到 /usr/local/libexec/站点名，不从仓库或 /srv 的可写目录作为长期 root 服务运行。

| 目录 | 内容 |
| --- | --- |
| scripts | 发布、带迁移发布、回滚、备份、清理、状态检查及内部 helper |
| systemd | 应用、MySQL、定时备份；默认使用 backup-only，验证后再启用自动清理 |
| templates | 配置样例、Nginx、SSH、证书续期 hook 和日志容量模板 |
| tests | Linux 模拟服务控制测试及单独实例的真实恢复演练；不在生产主机运行恢复演练 |

`*.example`、含 `@...@` 的模板不能直接运行；先填写参数。应用与备份配置放服务器 `/srv/studwell/config`；root 通知和巡检配置放 `/etc/站点名`；生成的站点工具位于 Linux 的独立目录，安装后统一使用 `PKG="$BASE/deploy-tools"`。不在模板中填写密码、私钥、Token 或真实连接串。

脚本安装位置为 `/srv/studwell/scripts`，不从仓库目录直接执行。`build-release.sh`、`switch-checked.sh` 是内部 helper。本地示例可用同一 OS 用户维护和运行；公网按部署指南第 10.1 节使用独立运行账号，root 检查程序安装在 /usr/local/libexec/站点名，不能从部署者可写目录执行。

普通发布：`deploy.sh [--commit 完整40位SHA] [--force]`。带迁移发布：`migrate-release.sh --commit 完整40位SHA`，保留交互终端，不通过 tee/重定向包裹。新源码需先提交到远端才能被服务器获取；未提交的本地改动不会进入 git archive。

完整 SHA 必须在配置分支已获取的历史中。浅克隆若缺少目标历史，先有意识地补充 fetch 深度，核对后重试，不绕过祖先检查。

`bash ops/tests/run.sh` 不需要 sudo，保留临时夹具与日志。`restore-review.sh` 只用于本地 Staging，使用预留的回环 3307/3011，初始化独立临时 MySQL 并复制备份、源码（需预留数 GB 磁盘），会保留含真实数据的 700 临时目录供检查。使用前阅读脚本，结束后确认隔离进程退出并清除对应目录。它不是正式恢复或部署脚本。
