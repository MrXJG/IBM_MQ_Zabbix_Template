# IBM MQ Zabbix 监控模板

完整的 IBM MQ 监控解决方案，基于 Zabbix 7.4 低级发现（LLD）技术实现自动化监控。

## 📋 目录

- [功能特性](#功能特性)
- [系统要求](#系统要求)
- [快速开始](#快速开始)
- [监控指标](#监控指标)
- [告警规则](#告警规则)
- [故障排查](#故障排查)
- [进阶配置](#进阶配置)

---

## ✨ 功能特性

### 🔍 自动发现
- **队列管理器发现**：自动发现所有运行中的队列管理器
- **队列发现**：自动发现所有本地队列（QLOCAL），过滤系统队列
- **通道发现**：自动发现所有通道，过滤 SYSTEM 开头的系统通道

### 📊 监控指标
- **队列管理器**：状态、运行通道数、非活动通道数
- **队列**：当前深度、最大深度、使用率、输入/输出进程数、队列状态
- **通道**：通道状态（运行/停止）
- **服务可用性**：IBM MQ 端口 1414 可达性

### 🚨 告警功能
- 队列使用率告警（警告 75%，严重 90%）
- 队列管理器状态异常告警
- 队列消息堆积告警（有消息但无消费者）
- 队列禁用状态告警
- 服务器连接通道异常告警

### 📈 可视化
- 队列深度与容量图表
- 队列使用率百分比图表
- 进程活动图表（输入/输出进程）
- 通道统计图表
- 内置仪表板

---

## 🔧 系统要求

### Zabbix 环境
- **Zabbix Server**：7.4 或更高版本
- **Zabbix Agent**：1.x（被动模式）
- **配置目录**：`/etc/zabbix/zabbix_agentd.d/`（Agent 1）

### IBM MQ 环境
- **IBM MQ 版本**：8.0 或更高版本
- **必需用户**：mqm（IBM MQ 管理用户）
- **必需命令**：`dspmq`、`runmqsc`

### 操作系统
- **支持平台**：Linux（RHEL/CentOS/Ubuntu）
- **必需工具**：bash、sudo、grep、sed

---

## 🚀 快速开始

### 步骤 1：准备监控脚本

将以下文件上传到 IBM MQ 服务器的 `/root` 目录：
```bash
ibm_mq_discovery.sh    # 统一发现脚本
ibm_mq_metric.sh       # 统一指标采集脚本
quick_deploy.sh        # 一键部署脚本
```

### 步骤 2：执行一键部署

在 IBM MQ 服务器上执行：
```bash
cd /root
chmod +x quick_deploy.sh
sudo ./quick_deploy.sh
```

部署脚本会自动完成：
1. ✅ 创建脚本目录 `/etc/zabbix/scripts/ibm-mq/`
2. ✅ 安装监控脚本并设置权限
3. ✅ 配置 sudoers 权限（zabbix 用户免密执行 mqm 命令）
4. ✅ 创建 UserParameter 配置文件
5. ✅ 重启 Zabbix Agent
6. ✅ 验证配置

### 步骤 3：导入 Zabbix 模板

1. 登录 Zabbix Web 界面
2. 进入 `配置` → `模板` → `导入`
3. 选择 `Template_IBM_MQ_Complete.yaml`
4. 点击 `导入`

### 步骤 4：应用模板到主机

1. 进入 `配置` → `主机`
2. 选择 IBM MQ 服务器主机
3. 点击 `模板` 标签
4. 链接模板：`IBM MQ by Script`
5. 点击 `更新`

### 步骤 5：验证监控

等待 5-10 分钟后：
1. 进入 `监测` → `最新数据`
2. 选择 IBM MQ 主机
3. 查看是否有数据采集

---

## 📊 监控指标

### 队列管理器监控

| 监控项 | 键值 | 说明 |
|--------|------|------|
| 队列管理器状态 | `ibm.mq.qmgr.metric[{#QMGR.NAME},STATUS]` | 1=Running, 0=其他 |
| 运行中通道数 | `ibm.mq.qmgr.metric[{#QMGR.NAME},CHANNELS_RUNNING]` | 活动通道数量 |
| 非活动通道数 | `ibm.mq.qmgr.metric[{#QMGR.NAME},CHANNELS_INACTIVE]` | 非活动通道数量 |

### 队列监控

| 监控项 | 键值 | 说明 |
|--------|------|------|
| 当前深度 | `ibm.mq.queue.metric[{#QMGR.NAME},{#QUEUE.NAME},CURDEPTH]` | 队列中的消息数量 |
| 最大深度 | `ibm.mq.queue.metric[{#QMGR.NAME},{#QUEUE.NAME},MAXDEPTH]` | 队列容量 |
| 使用率百分比 | `ibm.mq.queue.usage.percent[{#QMGR.NAME},{#QUEUE.NAME}]` | 计算值：(当前深度/最大深度)*100 |
| 输入进程数 | `ibm.mq.queue.metric[{#QMGR.NAME},{#QUEUE.NAME},IPPROCS]` | 写入消息的进程数 |
| 输出进程数 | `ibm.mq.queue.metric[{#QMGR.NAME},{#QUEUE.NAME},OPPROCS]` | 读取消息的进程数 |
| 队列状态 | `ibm.mq.queue.status[{#QMGR.NAME},{#QUEUE.NAME}]` | 1=启用, 0=禁用 |

### 通道监控

| 监控项 | 键值 | 说明 |
|--------|------|------|
| 通道状态 | `ibm.mq.channel.status[{#QMGR.NAME},{#CHANNEL.NAME}]` | 1=RUNNING, 0=其他 |

---

## 🚨 告警规则

### 队列告警

| 告警名称 | 触发条件 | 严重程度 | 说明 |
|----------|----------|----------|------|
| Queue usage is critically high | 使用率 > 90% | 严重 | 队列接近满载 |
| Queue usage is high | 使用率 > 75% | 警告 | 队列使用率偏高 |
| Messages stuck | 有消息但无消费者 | 警告 | 消息堆积 |
| Queue is disabled | 队列被禁用 | 警告 | 队列不可用 |

### 队列管理器告警

| 告警名称 | 触发条件 | 严重程度 | 说明 |
|----------|----------|----------|------|
| Queue Manager is down | 状态 = 0 | 灾难 | 队列管理器未运行 |

### 通道告警

| 告警名称 | 触发条件 | 严重程度 | 说明 |
|----------|----------|----------|------|
| Server connection channel is not running | SVRCONN 类型通道未运行 | 警告 | 服务器连接通道异常 |

### 服务告警

| 告警名称 | 触发条件 | 严重程度 | 说明 |
|----------|----------|----------|------|
| Service is down | 端口 1414 不可达 | 严重 | IBM MQ 服务不可用 |

---

## 🔍 故障排查

### 问题 1：队列发现返回空数据

**症状**：
```bash
sudo -u zabbix /etc/zabbix/scripts/ibm-mq/ibm_mq_discovery.sh queue
{"data":[]}
```

**排查步骤**：

1. **检查 mqm 用户权限**：
```bash
sudo -u mqm dspmq
```
应该显示队列管理器列表。

2. **检查 zabbix 用户 sudo 权限**：
```bash
sudo -u zabbix sudo -u mqm dspmq
```
如果提示密码或权限错误，检查 `/etc/sudoers.d/zabbix-ibm-mq`。

3. **检查 sudoers 配置**：
```bash
cat /etc/sudoers.d/zabbix-ibm-mq
```
应该包含：
```
Defaults:zabbix !requiretty
zabbix ALL=(mqm) NOPASSWD: /usr/bin/dspmq
zabbix ALL=(mqm) NOPASSWD: /usr/bin/runmqsc
zabbix ALL=(mqm) NOPASSWD: /bin/bash
```

4. **手动修复 sudoers**：
```bash
cd /etc/zabbix/scripts/ibm-mq
sudo ./fix_sudoers.sh
```

### 问题 2：计算监控项显示 "not enough data"

**症状**：队列使用率百分比无法计算。

**原因**：依赖的监控项（CURDEPTH、MAXDEPTH）还没有足够的历史数据。

**解决方案**：等待 2-3 分钟，让 Zabbix 完成数据采集周期。

### 问题 3：通道发现包含通配符 "*"

**症状**：发现了名称为 "*" 的通道，导致监控项创建失败。

**解决方案**：
1. 重新上传最新版本的 `ibm_mq_discovery.sh`
2. 手动删除错误的监控项
3. 在发现规则中点击 "立即执行" 重新发现

### 问题 4：从 Zabbix Server 无法获取数据

**测试命令**：
```bash
# 在 Zabbix Server 上执行
zabbix_get -s <IBM_MQ_IP> -k ibm.mq.queue.discovery.all
```

**可能原因**：
1. Zabbix Agent 未运行
2. 防火墙阻止 10050 端口
3. UserParameter 配置错误

**解决步骤**：
```bash
# 检查 Agent 状态
systemctl status zabbix-agent

# 检查端口
netstat -tuln | grep 10050

# 检查配置文件
cat /etc/zabbix/zabbix_agentd.d/ibm-mq.conf

# 重启 Agent
systemctl restart zabbix-agent
```

---

## ⚙️ 进阶配置

### 自定义告警阈值

在 Zabbix Web 界面修改宏：

| 宏名称 | 默认值 | 说明 |
|--------|--------|------|
| `{$IBM.MQ.QUEUE.USAGE.WARN}` | 75 | 队列使用率警告阈值（%） |
| `{$IBM.MQ.QUEUE.USAGE.CRIT}` | 90 | 队列使用率严重阈值（%） |
| `{$IBM.MQ.PORT}` | 1414 | IBM MQ 监听端口 |

修改方法：
1. `配置` → `主机` → 选择 IBM MQ 主机
2. 点击 `宏` 标签
3. 覆盖模板宏的值

### 过滤特定队列

如果不想监控某些队列，可以修改 `ibm_mq_discovery.sh` 脚本，添加过滤条件：

```bash
# 在脚本中添加排除规则（第 73 行附近）
if [[ ! $current_queue =~ ^SYSTEM\. ]] && \
   [[ ! $current_queue =~ ^AMQ\. ]] && \
   [[ ! $current_queue =~ ^YOUR_EXCLUDE_PATTERN ]]; then
```

### 调整采集频率

修改监控项原型的 `delay` 参数：
- 队列深度：默认 1m（高频）
- 最大深度：默认 5m（低频，不常变化）
- 队列管理器状态：默认 1m

---

## 📁 文件说明

```
IBM_MQ_Zabbix_Template/
├── Template_IBM_MQ_Complete.yaml    # Zabbix 模板文件
├── scripts/
│   ├── ibm_mq_discovery.sh          # 统一发现脚本
│   ├── ibm_mq_metric.sh             # 统一指标采集脚本
│   └── quick_deploy.sh              # 一键部署脚本
└── README.md                        # 使用说明（本文件）
```

---

## 🤝 技术支持

如遇问题，请检查：
1. Zabbix Agent 日志：`/var/log/zabbix/zabbix_agentd.log`
2. 脚本执行权限：`ls -l /etc/zabbix/scripts/ibm-mq/`
3. sudoers 配置：`visudo -c -f /etc/sudoers.d/zabbix-ibm-mq`

---

## 📝 版本历史

- **v1.0** (2025-10-22)
  - 初始版本发布
  - 支持队列管理器、队列、通道自动发现
  - 完整的监控指标和告警规则
  - 一键部署脚本

---

## 📜 许可证

本项目仅供学习和参考使用。

---

**祝你使用愉快！** 🎉
