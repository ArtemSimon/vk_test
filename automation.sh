#!/bin/bash
set -euo pipefail

USER="${1:-$(whoami)}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Deploy: Hello World (app + monitor)"

# 1. Зависимости 
sudo apt-get update -qq
sudo apt-get install -y -qq python3 python3-pip curl

# Обновляем Python-пакеты
pip3 install --user --upgrade -r "$PROJECT_DIR/requirements.txt" >/dev/null

# 2. Логи 
sudo mkdir -p /var/log/hello-world
sudo touch /var/log/hello-world/monitor.log
sudo chown "$USER":"$USER" /var/log/hello-world/monitor.log
sudo chmod 644 /var/log/hello-world/monitor.log

chmod +x "$PROJECT_DIR/monitor.sh"

# 3. Юниты
cat > /tmp/app_hello_word.service <<EOF
[Unit]
Description=Hello World App
After=network.target

[Service]
Type=simple
User=$USER
WorkingDirectory=$PROJECT_DIR
EnvironmentFile=$PROJECT_DIR/app.env
ExecStart=$(which python3) -m uvicorn app:app --host 127.0.0.1 --port $APP_PORT
Restart=on-failure


[Install]
WantedBy=multi-user.target
EOF

cat > /tmp/monitor.service <<EOF
[Unit]
Description=Hello World Monitor
After=app_hello_word.service
Requires=app_hello_word.service

[Service]
Type=simple
User=$USER
WorkingDirectory=$PROJECT_DIR
ExecStart=/bin/bash $PROJECT_DIR/monitor.sh
Restart=always

[Install]
WantedBy=multi-user.target
EOF

# 4. Необходимо для выдачи привелегий пользователю 
sudoers_file="/etc/sudoers.d/monitor"
if [[ ! -f "$sudoers_file" ]]; then
    cat > /tmp/monitor <<EOF
$USER ALL=(root) NOPASSWD: /bin/systemctl is-active app_hello_word, /bin/systemctl restart app_hello_word, /bin/systemctl start app_hello_word
EOF
    sudo mv /tmp/monitor "$sudoers_file"
    sudo chmod 440 "$sudoers_file"
fi

# 5. Обновление скрипта  
# Останавливаем, если уже работают
systemctl is-active --quiet monitor && \
    sudo systemctl stop monitor app_hello_word 2>/dev/null || true

sudo mv /tmp/app_hello_word.service /etc/systemd/system/
sudo mv /tmp/monitor.service /etc/systemd/system/

# 6. Запуск 
sudo systemctl daemon-reload
sudo systemctl enable --now app_hello_word monitor

# 7. Проверка 
echo -n "Проверка:"
if curl -sf --max-time 3 "http://localhost:8080" | grep -q "Hello World"; then
    echo "OK"
else
    echo "FAIL"
    exit 1
fi

echo "Готово. Логи: tail -f /var/log/monitor.log"