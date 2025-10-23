#!/bin/bash
#
# IBM MQ 统一发现脚本
# 功能：根据参数发现队列管理器、队列或通道
# 参数：$1 = 发现类型 (qmgr|queue|channel)
#       $2 = 队列管理器名称（仅channel类型需要）
# 返回：JSON格式的发现数据

DISCOVERY_TYPE=$1
QMGR=$2

case "$DISCOVERY_TYPE" in
    qmgr)
        # 发现所有队列管理器
        echo -n '{"data":['
        first=true
        
        if command -v dspmq &> /dev/null; then
            while IFS= read -r line; do
                if [[ $line =~ QMNAME\(([^\)]+)\) ]]; then
                    qmgr_name="${BASH_REMATCH[1]}"
                    
                    status="Unknown"
                    if [[ $line =~ STATUS\(([^\)]+)\) ]]; then
                        status="${BASH_REMATCH[1]}"
                    fi
                    
                    if [ "$first" = false ]; then
                        echo -n ','
                    fi
                    first=false
                    
                    echo -n "{
                        \"{#QMGR.NAME}\":\"$qmgr_name\",
                        \"{#QMGR.STATUS}\":\"$status\"
                    }"
                fi
            done < <(sudo -u mqm dspmq 2>/dev/null)
        fi
        
        echo -n ']}'
        ;;
    
    queue)
        # 发现所有队列（包含队列管理器信息）
        echo -n '{"data":['
        first=true
        
        # 直接从所有运行中的队列管理器发现队列
        if command -v dspmq &> /dev/null && command -v runmqsc &> /dev/null; then
            # 获取所有队列管理器
            qmgr_list=$(sudo -u mqm dspmq 2>/dev/null | grep "Running" | sed 's/QMNAME(\([^)]*\)).*/\1/')
            
            for current_qmgr in $qmgr_list; do
                # 使用runmqsc一次性获取所有队列信息（切换到mqm用户）
                result=$(sudo -u mqm bash -c "echo 'DISPLAY QUEUE(*) QTYPE MAXDEPTH' | runmqsc $current_qmgr" 2>/dev/null)
                
                # 解析每个队列 - MQ输出是多行格式
                current_queue=""
                current_qtype=""
                current_maxdepth=""
                
                while IFS= read -r line; do
                    # 提取队列名和类型（在同一行）
                    if [[ $line =~ QUEUE\(([^\)]+)\)[[:space:]]+TYPE\(([^\)]+)\) ]]; then
                        # 先输出上一个队列（如果有）
                        if [[ -n "$current_queue" ]] && [[ "$current_qtype" == "QLOCAL" ]]; then
                            if [[ ! $current_queue =~ ^SYSTEM\. ]] && [[ ! $current_queue =~ ^AMQ\. ]]; then
                                if [ "$first" = false ]; then
                                    echo -n ','
                                fi
                                first=false
                                
                                echo -n "{
                                    \"{#QMGR.NAME}\":\"$current_qmgr\",
                                    \"{#QMGR.STATUS}\":\"Running\",
                                    \"{#QUEUE.NAME}\":\"$current_queue\",
                                    \"{#QUEUE.MAXDEPTH}\":\"${current_maxdepth:-5000}\"
                                }"
                            fi
                        fi
                        
                        # 开始新队列
                        current_queue="${BASH_REMATCH[1]}"
                        current_qtype="${BASH_REMATCH[2]}"
                        current_maxdepth=""
                    fi
                    
                    # 提取最大深度（可能在下一行）
                    if [[ $line =~ MAXDEPTH\(([^\)]+)\) ]]; then
                        current_maxdepth="${BASH_REMATCH[1]}"
                    fi
                done <<< "$result"
                
                # 输出最后一个队列
                if [[ -n "$current_queue" ]] && [[ "$current_qtype" == "QLOCAL" ]]; then
                    if [[ ! $current_queue =~ ^SYSTEM\. ]] && [[ ! $current_queue =~ ^AMQ\. ]]; then
                        if [ "$first" = false ]; then
                            echo -n ','
                        fi
                        first=false
                        
                        echo -n "{
                            \"{#QMGR.NAME}\":\"$current_qmgr\",
                            \"{#QMGR.STATUS}\":\"Running\",
                            \"{#QUEUE.NAME}\":\"$current_queue\",
                            \"{#QUEUE.MAXDEPTH}\":\"${current_maxdepth:-5000}\"
                        }"
                    fi
                fi
            done
        fi
        
        echo -n ']}'
        ;;
    
    channel)
        # 发现通道：如果没有指定QMGR，则发现所有QMGR的通道
        echo -n '{"data":['
        first=true
        
        if command -v runmqsc &> /dev/null; then
            if [ -z "$QMGR" ]; then
                # 没有指定QMGR，发现所有
                if command -v dspmq &> /dev/null; then
                    qmgr_list=$(sudo -u mqm dspmq 2>/dev/null | grep "Running" | sed 's/QMNAME(\([^)]*\)).*/\1/')
                    for current_qmgr in $qmgr_list; do
                        result=$(sudo -u mqm bash -c "echo 'DISPLAY CHANNEL(*) CHLTYPE CONNAME' | runmqsc $current_qmgr" 2>/dev/null)
                        
                        # 解析多行格式的通道信息
                        current_channel=""
                        current_chltype=""
                        current_conname=""
                        
                        while IFS= read -r line; do
                            # 提取CHANNEL名称
                            if [[ $line =~ CHANNEL\(([^\)]+)\) ]]; then
                                # 先输出上一个通道（如果有）
                                if [[ -n "$current_channel" ]] && [[ ! $current_channel =~ ^SYSTEM\. ]] && [[ "$current_channel" != "*" ]]; then
                                    if [ "$first" = false ]; then
                                        echo -n ','
                                    fi
                                    first=false
                                    
                                    echo -n "{
                                        \"{#CHANNEL.NAME}\":\"$current_channel\",
                                        \"{#QMGR.NAME}\":\"$current_qmgr\",
                                        \"{#CHANNEL.TYPE}\":\"$current_chltype\",
                                        \"{#CHANNEL.CONNAME}\":\"$current_conname\"
                                    }"
                                fi
                                
                                # 开始新通道
                                current_channel="${BASH_REMATCH[1]}"
                                current_chltype="UNKNOWN"
                                current_conname=""
                            fi
                            
                            # 提取CHLTYPE（可能在同一行或下一行）
                            if [[ $line =~ CHLTYPE\(([^\)]+)\) ]]; then
                                current_chltype="${BASH_REMATCH[1]}"
                            fi
                            
                            # 提取CONNAME（可能在下一行）
                            if [[ $line =~ CONNAME\(([^\)]+)\) ]]; then
                                current_conname="${BASH_REMATCH[1]}"
                            fi
                        done <<< "$result"
                        
                        # 输出最后一个通道
                        if [[ -n "$current_channel" ]] && [[ ! $current_channel =~ ^SYSTEM\. ]] && [[ "$current_channel" != "*" ]]; then
                            if [ "$first" = false ]; then
                                echo -n ','
                            fi
                            first=false
                            
                            echo -n "{
                                \"{#CHANNEL.NAME}\":\"$current_channel\",
                                \"{#QMGR.NAME}\":\"$current_qmgr\",
                                \"{#CHANNEL.TYPE}\":\"$current_chltype\",
                                \"{#CHANNEL.CONNAME}\":\"$current_conname\"
                            }"
                        fi
                    done
                fi
            else
                # 指定了QMGR，只发现该QMGR的通道
                result=$(sudo -u mqm bash -c "echo 'DISPLAY CHANNEL(*) CHLTYPE CONNAME' | runmqsc $QMGR" 2>/dev/null)
                
                # 解析多行格式的通道信息
                current_channel=""
                current_chltype=""
                current_conname=""
                
                while IFS= read -r line; do
                    # 提取CHANNEL名称
                    if [[ $line =~ CHANNEL\(([^\)]+)\) ]]; then
                        # 先输出上一个通道（如果有）
                        if [[ -n "$current_channel" ]] && [[ ! $current_channel =~ ^SYSTEM\. ]] && [[ "$current_channel" != "*" ]]; then
                            if [ "$first" = false ]; then
                                echo -n ','
                            fi
                            first=false
                            
                            echo -n "{
                                \"{#CHANNEL.NAME}\":\"$current_channel\",
                                \"{#QMGR.NAME}\":\"$QMGR\",
                                \"{#CHANNEL.TYPE}\":\"$current_chltype\",
                                \"{#CHANNEL.CONNAME}\":\"$current_conname\"
                            }"
                        fi
                        
                        # 开始新通道
                        current_channel="${BASH_REMATCH[1]}"
                        current_chltype="UNKNOWN"
                        current_conname=""
                    fi
                    
                    # 提取CHLTYPE（可能在同一行或下一行）
                    if [[ $line =~ CHLTYPE\(([^\)]+)\) ]]; then
                        current_chltype="${BASH_REMATCH[1]}"
                    fi
                    
                    # 提取CONNAME（可能在下一行）
                    if [[ $line =~ CONNAME\(([^\)]+)\) ]]; then
                        current_conname="${BASH_REMATCH[1]}"
                    fi
                done <<< "$result"
                
                # 输出最后一个通道
                if [[ -n "$current_channel" ]] && [[ ! $current_channel =~ ^SYSTEM\. ]] && [[ "$current_channel" != "*" ]]; then
                    if [ "$first" = false ]; then
                        echo -n ','
                    fi
                    first=false
                    
                    echo -n "{
                        \"{#CHANNEL.NAME}\":\"$current_channel\",
                        \"{#QMGR.NAME}\":\"$QMGR\",
                        \"{#CHANNEL.TYPE}\":\"$current_chltype\",
                        \"{#CHANNEL.CONNAME}\":\"$current_conname\"
                    }"
                fi
            fi
        fi
        
        echo -n ']}'
        ;;
    
    *)
        echo '{"data":[]}'
        exit 1
        ;;
esac
