#!/bin/bash
#
# IBM MQ 统一指标采集脚本
# 功能：根据对象类型和指标名称采集数据
# 参数：$1 = 对象类型 (qmgr|queue|channel)
#       $2 = 队列管理器名称
#       $3 = 对象名称（qmgr类型时为指标名，其他类型为队列/通道名）
#       $4 = 指标名称（仅queue和channel类型需要）
# 返回：指标值

OBJECT_TYPE=$1
QMGR=$2
OBJECT_NAME=$3
METRIC=$4

# 队列管理器指标采集
get_qmgr_metric() {
    local qmgr=$1
    local metric=$2
    
    case "$metric" in
        STATUS)
            if command -v dspmq &> /dev/null; then
                status=$(sudo -u mqm dspmq -m $qmgr 2>/dev/null | grep "STATUS" | sed 's/.*STATUS(\(.*\)).*/\1/')
                if [[ "$status" == "Running" ]]; then
                    echo "1"
                else
                    echo "0"
                fi
            else
                echo "0"
            fi
            ;;
        
        CHANNELS_RUNNING)
            if command -v runmqsc &> /dev/null; then
                count=$(sudo -u mqm bash -c "echo 'DISPLAY CHSTATUS(*) WHERE(STATUS EQ RUNNING)' | runmqsc $qmgr" 2>/dev/null | grep -c "CHANNEL(")
                echo "${count:-0}"
            else
                echo "0"
            fi
            ;;
        
        CHANNELS_INACTIVE)
            if command -v runmqsc &> /dev/null; then
                count=$(sudo -u mqm bash -c "echo 'DISPLAY CHSTATUS(*) WHERE(STATUS EQ INACTIVE)' | runmqsc $qmgr" 2>/dev/null | grep -c "CHANNEL(")
                echo "${count:-0}"
            else
                echo "0"
            fi
            ;;
        
        *)
            echo "0"
            ;;
    esac
}

# 队列指标采集
get_queue_metric() {
    local qmgr=$1
    local queue=$2
    local metric=$3
    
    if [ -z "$qmgr" ] || [ -z "$queue" ] || [ -z "$metric" ]; then
        echo "0"
        return 1
    fi
    
    if ! command -v runmqsc &> /dev/null; then
        echo "0"
        return 1
    fi
    
    case "$metric" in
        CURDEPTH|MAXDEPTH|IPPROCS|OPPROCS)
            result=$(sudo -u mqm bash -c "echo 'DISPLAY QUEUE($queue) $metric' | runmqsc $qmgr" 2>/dev/null | grep "$metric(" | sed "s/.*$metric(\(.*\)).*/\1/" | tr -d ' ')
            echo "${result:-0}"
            ;;
        
        STATUS)
            result=$(sudo -u mqm bash -c "echo 'DISPLAY QUEUE($queue) GET PUT' | runmqsc $qmgr" 2>/dev/null)
            get_enabled=$(echo "$result" | grep "GET(" | sed 's/.*GET(\(.*\)).*/\1/')
            put_enabled=$(echo "$result" | grep "PUT(" | sed 's/.*PUT(\(.*\)).*/\1/')
            
            if [[ "$get_enabled" == "ENABLED" ]] && [[ "$put_enabled" == "ENABLED" ]]; then
                echo "1"
            else
                echo "0"
            fi
            ;;
        
        *)
            echo "0"
            ;;
    esac
}

# 通道状态采集
get_channel_status() {
    local qmgr=$1
    local channel=$2
    
    if [ -z "$qmgr" ] || [ -z "$channel" ]; then
        echo "0"
        return 1
    fi
    
    if command -v runmqsc &> /dev/null; then
        status=$(sudo -u mqm bash -c "echo 'DISPLAY CHSTATUS($channel)' | runmqsc $qmgr" 2>/dev/null | grep "STATUS(" | head -1 | sed 's/.*STATUS(\(.*\)).*/\1/')
        
        if [[ "$status" == "RUNNING" ]]; then
            echo "1"
        else
            echo "0"
        fi
    else
        echo "0"
    fi
}

# 主逻辑
case "$OBJECT_TYPE" in
    qmgr)
        get_qmgr_metric "$QMGR" "$OBJECT_NAME"
        ;;
    
    queue)
        get_queue_metric "$QMGR" "$OBJECT_NAME" "$METRIC"
        ;;
    
    channel)
        get_channel_status "$QMGR" "$OBJECT_NAME"
        ;;
    
    *)
        echo "0"
        exit 1
        ;;
esac
