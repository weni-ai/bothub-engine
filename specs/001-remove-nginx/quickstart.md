# Quickstart: validate the NGINX removal (bothub-engine)

Run from the repository root, with Docker available.

## 1. Build the image from the branch

```bash
docker build -t bothub-engine:no-nginx .
```

## 2. NGINX is gone, everything else is still there

```bash
docker run --rm --entrypoint sh bothub-engine:no-nginx -c \
  'dpkg-query -W nginx nginx-common nginx-core 2>&1; ls /usr/sbin/nginx 2>&1'
# expected: "no packages found matching ..." and "No such file or directory"
```

Compare the package list with the current image (optional but recommended):

```bash
docker run --rm --entrypoint sh bothubit/bothub-engine:6.16.0 -c 'dpkg-query -W -f="${Package}\n" | sort' > /tmp/before.txt
docker run --rm --entrypoint sh bothub-engine:no-nginx -c 'dpkg-query -W -f="${Package}\n" | sort' > /tmp/after.txt
diff /tmp/before.txt /tmp/after.txt   # only nginx packages and their private libraries may disappear
```

## 3. The application still loads

```bash
docker run --rm --entrypoint sh bothub-engine:no-nginx -c \
  'cd /home/app && DJANGO_SETTINGS_MODULE=bothub.settings python -c "import django; django.setup(); import bothub.celery; print(\"imports ok\")"'
```

## 4. The default process starts and binds port 80

```bash
docker run --rm -d --name engine-check -e SECRET_KEY=check -e ALLOWED_HOSTS='*' bothub-engine:no-nginx
sleep 15; docker logs engine-check 2>&1 | tail -20   # gunicorn "Listening at: http://0.0.0.0:80"
docker rm -f engine-check
```

(The container may exit after `collectstatic` or fail to reach PostgreSQL in a bare environment; what matters is that no error mentions a missing package or library.)

## Success

- Step 2: no NGINX package or binary.
- Step 3: `imports ok`.
- Step 4: no error about missing packages.
