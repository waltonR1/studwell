# 部署工具

这里保存 Ubuntu 单机部署的脚本、systemd 单元和脱敏模板。运行约束以 [部署与运维](../docs/部署与运维.md) 为准；操作从 [部署指南](../docs/deployment/README.md) 开始。

部署示例统一使用 **Studwell / studwell**。先按[从零部署指南](../docs/deployment/README.md)准备系统环境和 Git 认证，拉取后再生成工具；用户、目录、服务、DB、证书和备份前缀需一起核对。

在 Linux 仓库根目录执行 `bash ops/render-site.sh acme /srv/acme/deploy-tools`，生成改名后的工具和文件名；已有目标目录会拒绝覆盖。先按指南创建用户与 /srv/acme，并用相应账号执行。后续安装只使用该副本。

| 目录 | 内容 |
| --- | --- |
| scripts | 发布、带迁移发布、回滚、备份、清理、状态检查及内部 helper |
| systemd | 应用、MySQL、定时备份、加密上传、巡检和故障通知；默认使用 backup-only，验证后再启用自动清理 |
| templates | 配置样例、Nginx、SSH、证书续期 hook、restic、SMTP 告警和日志容量模板 |
| tests | Linux 模拟服务控制测试及单独实例的真实恢复演练；不在生产主机运行恢复演练 |

`*.example`、含 `@...@` 的模板不能直接运行；先填写参数。应用与备份配置放服务器 `/srv/studwell/config`；root 通知和巡检配置放 `/etc/站点名`；生成的站点工具位于 Linux 的独立目录，安装后统一使用 `PKG="$BASE/deploy-tools"`。不在模板中填写密码、私钥、Token 或真实连接串。

脚本安装位置为 `/srv/studwell/scripts`，不从仓库目录直接执行。`build-release.sh`、`switch-checked.sh` 是内部 helper。本地示例可用同一 OS 用户维护和运行；公网按部署指南第 10.1 节使用独立运行账号，root 检查程序安装在 /usr/local/libexec/站点名，不能从部署者可写目录执行。

普通发布：`deploy.sh [--commit 完整40位SHA] [--force]`。带迁移发布：`migrate-release.sh --commit 完整40位SHA`，保留交互终端，不通过 tee/重定向包裹。新源码需先提交到远端才能被服务器获取；未提交的本地改动不会进入 git archive。

完整 SHA 必须在配置分支已获取的历史中。浅克隆若缺少目标历史，先有意识地补充 fetch 深度，核对后重试，不绕过祖先检查。

`bash ops/tests/run.sh` 不需要 sudo，保留临时夹具与日志。`restore-review.sh` 只用于本地 Staging，使用预留的回环 3307/3011，初始化独立临时 MySQL 并复制备份、源码（需预留数 GB 磁盘），会保留含真实数据的 700 临时目录供检查。使用前阅读脚本，结束后确认隔离进程退出并清除对应目录。它不是正式恢复或部署脚本。
