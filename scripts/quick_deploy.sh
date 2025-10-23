#!/bin/bash
#
# IBM MQ Zabbix 监控快速部署脚本
# 用途：自动部署所有监控脚本和配置
# 适用：Zabbix Agent2 on Linux
#
# 使用方法：
#   chmod +x quick_deploy.sh
#   sudo ./quick_deploy.sh
#

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 配置变量
SCRIPT_DIR="/etc/zabbix/scripts/ibm-mq"
AGENT_CONF_DIR="/etc/zabbix/zabbix_agentd.d"
CONF_FILE="${AGENT_CONF_DIR}/ibm-mq.conf"
ZABBIX_USER="zabbix"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}IBM MQ Zabbix 监控快速部署脚本${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# 检查是否为root用户
if [ "$EUID" -ne 0 ]; then 
    echo -e "${RED}错误：请使用 root 用户或 sudo 运行此脚本${NC}"
    exit 1
fi

# 步骤1: 创建脚本目录
echo -e "${YELLOW}步骤1: 创建脚本目录...${NC}"
if [ ! -d "$SCRIPT_DIR" ]; then
    mkdir -p "$SCRIPT_DIR"
    echo -e "${GREEN}✓ 目录创建成功: $SCRIPT_DIR${NC}"
else
    echo -e "${YELLOW}! 目录已存在: $SCRIPT_DIR${NC}"
fi

# 步骤2: 检查并安装监控脚本
echo -e "${YELLOW}步骤2: 检查监控脚本...${NC}"

# 定义源脚本位置（优先级顺序）
SOURCE_LOCATIONS=(
    "/root"                    # 优先检查root目录
    "$(pwd)"                   # 当前执行目录
    "$(dirname $0)"            # 脚本所在目录
)

SCRIPTS=("ibm_mq_discovery.sh" "ibm_mq_metric.sh")
FOUND_SOURCE=""

# 查找脚本源位置
for location in "${SOURCE_LOCATIONS[@]}"; do
    all_found=true
    for script in "${SCRIPTS[@]}"; do
        if [ ! -f "${location}/${script}" ]; then
            all_found=false
            break
        fi
    done
    
    if [ "$all_found" = true ]; then
        FOUND_SOURCE="$location"
        break
    fi
done

if [ -z "$FOUND_SOURCE" ]; then
    echo -e "${RED}✗ 未找到监控脚本！${NC}"
    echo -e "${YELLOW}请先上传以下脚本到 /root 目录：${NC}"
    for script in "${SCRIPTS[@]}"; do
        echo -e "  - ${script}"
    done
    echo ""
    echo -e "${YELLOW}上传方法：${NC}"
    echo "  1. 将脚本上传到 /root 目录："
    echo "     scp ibm_mq_*.sh root@192.168.1.6:/root/"
    echo ""
    echo "  2. SSH登录服务器后执行部署脚本："
    echo "     chmod +x quick_deploy.sh"
    echo "     sudo ./quick_deploy.sh"
    echo ""
    exit 1
fi

echo -e "${GREEN}✓ 找到脚本位置: ${FOUND_SOURCE}${NC}"

# 复制脚本到目标目录
for script in "${SCRIPTS[@]}"; do
    cp "${FOUND_SOURCE}/${script}" "${SCRIPT_DIR}/"
    echo -e "${GREEN}✓ 已安装: ${script}${NC}"
done

# 步骤3: 设置权限
echo -e "${YELLOW}步骤3: 设置脚本权限...${NC}"
chmod +x ${SCRIPT_DIR}/*.sh
chown ${ZABBIX_USER}:${ZABBIX_USER} ${SCRIPT_DIR}/*.sh
echo -e "${GREEN}✓ 权限设置完成${NC}"

# 步骤3.5: 配置sudoers（zabbix用户免密执行mqm命令）
echo -e "${YELLOW}步骤3.5: 配置sudoers权限...${NC}"

SUDOERS_FILE="/etc/sudoers.d/zabbix-ibm-mq"

cat > "${SUDOERS_FILE}" <<'EOF'
# Zabbix user can run IBM MQ commands as mqm user without password
Defaults:zabbix !requiretty
zabbix ALL=(mqm) NOPASSWD: /usr/bin/dspmq
zabbix ALL=(mqm) NOPASSWD: /usr/bin/runmqsc
zabbix ALL=(mqm) NOPASSWD: /bin/bash
EOF

chmod 0440 "${SUDOERS_FILE}"

# 验证sudoers语法
if visudo -c -f "${SUDOERS_FILE}" &> /dev/null; then
    echo -e "${GREEN}✓ sudoers配置成功${NC}"
else
    echo -e "${RED}✗ sudoers配置有误，已删除${NC}"
    rm -f "${SUDOERS_FILE}"
    exit 1
fi

# 步骤4: 创建UserParameter配置
echo -e "${YELLOW}步骤4: 创建 UserParameter 配置...${NC}"

cat > "${CONF_FILE}" <<'EOF'
# ============================================
# IBM MQ Zabbix 监控配置
# 创建时间: 自动生成
# ============================================

# 队列管理器发现
UserParameter=ibm.mq.qmgr.discovery,/etc/zabbix/scripts/ibm-mq/ibm_mq_discovery.sh qmgr

# 队列发现（单层LLD - 一次性发现所有QM和Queue）
UserParameter=ibm.mq.queue.discovery.all,/etc/zabbix/scripts/ibm-mq/ibm_mq_discovery.sh queue

# 通道发现
# 参数: $1=QueueManager（可选，不传则发现所有）
UserParameter=ibm.mq.channel.discovery[*],/etc/zabbix/scripts/ibm-mq/ibm_mq_discovery.sh channel "$1"

# 队列管理器指标采集
# 参数: $1=QueueManager, $2=Metric
# 指标类型: STATUS, CHANNELS_RUNNING, CHANNELS_INACTIVE
UserParameter=ibm.mq.qmgr.metric[*],/etc/zabbix/scripts/ibm-mq/ibm_mq_metric.sh qmgr "$1" "$2"

# 队列指标采集
# 参数: $1=QueueManager, $2=QueueName, $3=Metric
# 指标类型: CURDEPTH, MAXDEPTH, IPPROCS, OPPROCS, STATUS
UserParameter=ibm.mq.queue.metric[*],/etc/zabbix/scripts/ibm-mq/ibm_mq_metric.sh queue "$1" "$2" "$3"

# 队列状态采集（STATUS指标的别名）
UserParameter=ibm.mq.queue.status[*],/etc/zabbix/scripts/ibm-mq/ibm_mq_metric.sh queue "$1" "$2" STATUS

# 通道状态采集
# 参数: $1=QueueManager, $2=ChannelName
# 返回: 1=RUNNING, 0=其他
UserParameter=ibm.mq.channel.status[*],/etc/zabbix/scripts/ibm-mq/ibm_mq_metric.sh channel "$1" "$2"
EOF

echo -e "${GREEN}✓ 配置文件创建成功: ${CONF_FILE}${NC}"

# 步骤5: 测试脚本
echo -e "${YELLOW}步骤5: 测试监控脚本...${NC}"

echo -e "${YELLOW}  测试sudoers配置...${NC}"
if sudo -u ${ZABBIX_USER} sudo -u mqm dspmq &> /dev/null; then
    echo -e "${GREEN}  ✓ sudoers配置正常${NC}"
else
    echo -e "${RED}  ✗ sudoers配置有问题，zabbix用户无法执行mqm命令${NC}"
    echo -e "${YELLOW}  请检查 /etc/sudoers.d/zabbix-ibm-mq${NC}"
fi

echo -e "${YELLOW}  测试队列发现...${NC}"
if sudo -u ${ZABBIX_USER} ${SCRIPT_DIR}/ibm_mq_discovery.sh queue | grep -q "data"; then
    queue_count=$(sudo -u ${ZABBIX_USER} ${SCRIPT_DIR}/ibm_mq_discovery.sh queue | grep -o '{"#QUEUE.NAME"' | wc -l)
    echo -e "${GREEN}  ✓ 队列发现测试通过（发现 $queue_count 个队列）${NC}"
else
    echo -e "${YELLOW}  ! 队列发现返回空数据${NC}"
fi

# 步骤6: 重启 Zabbix Agent
echo -e "${YELLOW}步骤6: 重启 Zabbix Agent...${NC}" 

if systemctl is-active --quiet zabbix-agent; then
    systemctl restart zabbix-agent
    sleep 2
    if systemctl is-active --quiet zabbix-agent; then
        echo -e "${GREEN}✓ Zabbix Agent 重启成功${NC}"
    else
        echo -e "${RED}✗ Zabbix Agent 重启失败${NC}"
        systemctl status zabbix-agent
        exit 1
    fi
else
    echo -e "${RED}✗ Zabbix Agent 未运行，请先启动服务${NC}"
    exit 1
fi

# 步骤7: 验证配置
echo -e "${YELLOW}步骤7: 验证配置...${NC}"

# 检查配置文件语法
if zabbix_agentd -t ibm.mq.queue.discovery.all 2>&1 | grep -q "NOTSUPPORTED"; then
    echo -e "${RED}✗ UserParameter 配置可能有问题${NC}"
else
    echo -e "${GREEN}✓ UserParameter 配置正常${NC}"
fi

# 显示部署总结
echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}部署完成！${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${GREEN}已部署的脚本：${NC}"
ls -lh ${SCRIPT_DIR}/*.sh
echo ""
echo -e "${GREEN}配置文件：${NC}"
echo "  ${CONF_FILE}"
echo ""
echo -e "${YELLOW}下一步操作：${NC}"
echo "  1. 在 Zabbix Server 上测试连接："
echo "     zabbix_get -s <被监控主机IP> -k ibm.mq.queue.discovery.all"
echo ""
echo "  2. 导入模板："
echo "     Template_IBM_MQ_Complete.yaml"
echo ""
echo "  3. 将模板应用到主机"
echo ""
echo -e "${YELLOW}测试命令示例：${NC}"
echo "  # 发现所有队列（包含QM信息）"
echo "  sudo -u ${ZABBIX_USER} ${SCRIPT_DIR}/ibm_mq_discovery.sh queue"
echo ""
echo "  # 获取队列深度（替换为实际的QM和Queue名称）"
echo "  sudo -u ${ZABBIX_USER} ${SCRIPT_DIR}/ibm_mq_metric.sh queue QMGR_NAME QUEUE_NAME CURDEPTH"
echo ""
echo -e "${GREEN}部署日志已保存到: /tmp/ibm-mq-zabbix-deploy.log${NC}"

# 保存部署日志
{
    echo "部署时间: $(date)"
    echo "脚本目录: ${SCRIPT_DIR}"
    echo "配置文件: ${CONF_FILE}"
    echo "部署文件:"
    ls -lh ${SCRIPT_DIR}/*.sh
} > /tmp/ibm-mq-zabbix-deploy.log

echo ""
echo -e "${GREEN}🎉 祝你使用愉快！${NC}"
