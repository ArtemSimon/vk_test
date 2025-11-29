#!/bin/bash
# monitor.sh — Мониторинг FastAPI приложения 



# Функция валидации лог файла 
validate_log_file() {
    local log_file="$1"

    # Проверяем, существует ли путь
    if [ -e "$log_file" ]; then
        # Проверка на симплинк
        if [ -L "$log_file" ]; then
            echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: log file path is a symlink: $log_file" >&2
            return 1
        fi
        #  Провверка на то что это директория
        if [ -d "$log_file" ]; then
            echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: log file path is a directory: $log_file" >&2
            return 1
        fi
        # Проверка на обычный файл
        if [ ! -f "$log_file" ]; then
            echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: log path exists but is not a regular file: $log_file" >&2
            return 1
        fi
    else
        if [ ! -f "$log_file" ]; then
            if ! touch "$log_file" 2>/dev/null || ! chmod 644 "$log_file" 2>/dev/null; then
                echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: failed to create log file: $log_file" >&2
                return 1
            fi
            echo "$(date '+%Y-%m-%d %H:%M:%S') - Info: created log file: $log_file" >&2
        fi
    return 0
}

# Функция логирование 
log() {
    local level="$1" message="$2" timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $message" >> "$LOG_FILE"
    # Выводим в stderr только ошибки/предупреждения 
    if [ "$level" = "ERROR" ] || [ "$level" = "WARN" ]; then
        echo "[$timestamp] [$level] $message" >&2
    fi
}

# Функция проверка доступности сервиса 
check_monitoring_service() {
    local url="$1"
    local http_code
    local curl_exit_code

    # Выполняем curl с таймаутом, без вывода тела, только код
    http_code=$(curl -sSfL --max-time 5 -o /dev/null -w "%{http_code}" "$url" 2>&1)
    curl_exit_code=$?

    if [ $curl_exit_code -ne 0 ]; then
        log "ERROR" "Service check failed (URL: $url, curl exit code: $curl_exit_code, details: $http_code)"
        return 1
    elif [[ ! "$http_code" =~ ^[23][0-9]{2}$ ]]; then
        log "WARN" "Service returned non-success HTTP code (URL: $url, HTTP code: $http_code)"
        return 1
    else
        log "INFO" "Service is healthy (URL: $url, HTTP code: $http_code)"
        return 0
    fi
}

# Функция перезапуск приложения
restart_app() {
    log "INFO" "Initiating app restart..."

    if sudo systemctl is-active --quiet hello-world-app; then
        sudo systemctl restart hello-world-app
    else
        sudo systemctl start hello-world-app
    fi
    sleep 5

    # Проверяем, поднялось ли
    if check_monitoring_service "$URL"; then
        log "INFO" "App restarted successfully (PID: $new_pid)"
    else
        log "ERROR" "App restart failed — service still unavailable (PID: $new_pid)"
    fi
}

main() {
    # Обработка обязательных параметров
    declare -a REQUIRED_VARS=("APP_PORT" "CHECK_INTERVAL" "LOG_FILE","URL")

    for var in "${REQUIRED_VARS[@]}"; do
        # "${!var+x}" — безопасный способ проверить наличие переменной
        if [[ -z "${!var+x}" ]] || [[ -z "${!var}" ]]; then
            log_error "Required parameter '$var' is not set or empty"
            exit 1
        fi
    done


    #  Инициализация параметров 
    log "INFO" " Monitoring script started "
    log "INFO" "Config: URL=$URL, Interval=${CHECK_INTERVAL}s, Log=$LOG_FILE"

    # Валидация лог-файла 
    if ! validate_log_file "$LOG_FILE"; then
        log "ERROR" "Log file validation failed. Exiting."
        exit 1
    fi

    #  Основной цикл мониторинга 
    while true; do
        if ! check_monitoring_service "$URL"; then
            log "WARN" "Service is down — triggering restart"
            restart_app
        fi
        sleep "$CHECK_INTERVAL"
    done
}
main    