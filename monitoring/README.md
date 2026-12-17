# Мониторинг Ubuntu Server

Скопируйте compose.yml, prometheus.yml и datasources.yml в ~/monitoring на учебной ВМ. Выполните в нём docker compose config -q и docker compose up -d. Проверьте docker compose ps. cAdvisor работает с повышенными правами и доступом к сокету Docker. Используйте только выделенную ВМ.

С управляющего узла откройте туннель.

```bash
ssh -N -L 127.0.0.1:3000:127.0.0.1:3000 -L 127.0.0.1:9090:127.0.0.1:9090 devops
```

Проверьте три цели на http://127.0.0.1:9090/targets. Войдите в Grafana на http://127.0.0.1:3000, смените начальный пароль и импортируйте dashboard.json. Источник prometheus-lab создаётся автоматически. Дождитесь накопления минутного окна метрик.

Для остановки выполните docker compose stop, для запуска docker compose start. Команда down сохраняет именованные тома. Флаг -v удаляет их вместе с историей.
