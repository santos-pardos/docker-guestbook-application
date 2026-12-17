# Simple Guestbook Application con Docker 

Libro de visitas en **PHP 8.3 + Apache + MySQL**: los visitantes dejan un mensaje y la página muestra todos los mensajes guardados (AJAX con `fetch`).

Esta versión despliega la aplicación con contenedores, de dos formas:

1. **Contenedores sueltos** con `docker run` (app + MySQL), cargando la base de datos a mano.
2. **Docker Compose**, con todo automatizado en un solo fichero.

**Topics**: PHP, MySQL, Docker, Docker Compose, AJAX, CSS

---

## Arquitectura

```
                    puerto 8080                        puerto 3306
  Navegador  ───────────────────►  guestbook-app  ───────────────────►  guestbook-db
                                   Apache + PHP 8.3                      MySQL 8.4
                                   (imagen propia)                       (imagen oficial)
                                          │                                   │
                                          └──────── red guestbook-net ────────┘
                                                                              │
                                                                   volumen guestbook-data
                                                                   (/var/lib/mysql)
```

| Contenedor | Imagen | Función |
|---|---|---|
| `guestbook-app` | `guestbook-app` (construida con el `Dockerfile`) | Sirve la web y los PHP en el puerto 80 (publicado en el 8080) |
| `guestbook-db` | `mysql:8.4` | Base de datos `guestbook_db` con la tabla `messages` |

---

## Estructura del repositorio

```
simple-guestbook-application/
├── Dockerfile            ← imagen de la app (PHP 8.3 + Apache + pdo_mysql)
├── docker-compose.yml    ← app + MySQL con un solo comando
├── config.php            ← lee la conexión de variables de entorno
├── db.php
├── index.html
├── submit.php
├── fetch.php
├── guestbook.sql         ← crea la base de datos y la tabla
├── css/
│   └── style.css
└── js/
    └── main.js
```

---

## Ficheros de Docker

### `config.php`

El `config.php` original tenía `localhost` escrito a mano. En Docker, MySQL está en **otro contenedor**, así que la conexión se lee de variables de entorno. Si no existen, se usan los valores de siempre, así que la instalación clásica en un servidor (EC2) sigue funcionando igual.

```php
<?php
// Database configuration
// Lee la conexión de variables de entorno (docker run -e ... / docker-compose.yml).
// Si no existen, usa los valores de siempre (instalación clásica en EC2).
$host     = getenv('DB_HOST')     ?: 'localhost';
$dbname   = getenv('DB_NAME')     ?: 'guestbook_db';
$username = getenv('DB_USER')     ?: 'root';
$password = getenv('DB_PASSWORD') ?: '';
?>
```

| Variable | Significado | Valor en este ejemplo |
|---|---|---|
| `DB_HOST` | Dónde está MySQL | `guestbook-db` (docker run) / `db` (Compose) |
| `DB_NAME` | Base de datos | `guestbook_db` |
| `DB_USER` | Usuario | `root` |
| `DB_PASSWORD` | Contraseña | `RootPass_2026` |

### `Dockerfile`

```dockerfile
# Imagen oficial de PHP 8.3 con Apache (lo mismo que había en la EC2: Apache + PHP 8.3)
FROM php:8.3-apache

# La app usa PDO para hablar con MySQL: instalamos el driver pdo_mysql
RUN docker-php-ext-install pdo_mysql

# Copiamos solo el código de la aplicación a la raíz de Apache
WORKDIR /var/www/html
COPY index.html *.php ./
COPY css/ ./css/
COPY js/ ./js/

# Apache escucha en el puerto 80 dentro del contenedor
EXPOSE 80

# No hace falta CMD: la imagen base ya arranca Apache en primer plano (apache2-foreground)
```

### `docker-compose.yml`

```yaml
services:

  db:
    image: mysql:8.4
    restart: unless-stopped
    environment:
      MYSQL_ROOT_PASSWORD: RootPass_2026
      # OJO: NO ponemos MYSQL_DATABASE porque guestbook.sql ya hace
      # "CREATE DATABASE guestbook_db" y daría error si la base ya existiera.
    volumes:
      - db-data:/var/lib/mysql
      # Todo lo que hay en /docker-entrypoint-initdb.d se ejecuta automáticamente
      # la PRIMERA vez que arranca MySQL (cuando el volumen está vacío)
      - ./guestbook.sql:/docker-entrypoint-initdb.d/01-guestbook.sql:ro
    healthcheck:
      # -h 127.0.0.1 fuerza TCP: solo responde cuando MySQL ya está listo de verdad
      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -uroot -p$$MYSQL_ROOT_PASSWORD --silent"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 30s

  app:
    build: .
    image: guestbook-app
    restart: unless-stopped
    ports:
      - "8080:80"
    environment:
      DB_HOST: db              # nombre del servicio de MySQL en este fichero
      DB_NAME: guestbook_db
      DB_USER: root
      DB_PASSWORD: RootPass_2026
    depends_on:
      db:
        condition: service_healthy   # espera a que MySQL esté listo

volumes:
  db-data:
```

### `guestbook.sql` (ya incluido en el repositorio)

```sql
CREATE DATABASE guestbook_db;

USE guestbook_db;

CREATE TABLE messages (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  message TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

> ⚠️ Como el `.sql` ya hace `CREATE DATABASE guestbook_db`, el contenedor de MySQL se lanza **sin** la variable `MYSQL_DATABASE`. Si la pusiéramos, la base ya existiría al ejecutar el script, MySQL daría el error `ERROR 1007: Can't create database 'guestbook_db'; database exists` y el contenedor no llegaría a arrancar.

---

## Requisitos

- Docker Engine (o Docker Desktop) con el plugin **Docker Compose v2** (`docker compose version`).
- Git.

```bash
git clone https://github.com/TU_USUARIO/simple-guestbook-application.git
cd simple-guestbook-application
```

> 💡 **Windows / PowerShell**: los comandos largos usan `\` al final de línea para continuar (Linux, Mac, Git Bash). En PowerShell cambia `\` por la comilla invertida `` ` `` o escribe el comando en una sola línea.

---

## Parte 1: Contenedores sueltos (`docker run`)

### 1. Crear la red y el volumen

```bash
docker network create guestbook-net
docker volume create guestbook-data
```

- La **red** permite que la app encuentre a MySQL por su nombre de contenedor (`guestbook-db`).
- El **volumen** guarda los datos de MySQL aunque se borre el contenedor.

### 2. Lanzar MySQL

```bash
docker run -d --name guestbook-db --network guestbook-net \
  -e MYSQL_ROOT_PASSWORD=RootPass_2026 \
  -v guestbook-data:/var/lib/mysql \
  mysql:8.4
```

Espera a que MySQL esté listo:

```bash
docker logs -f guestbook-db
```

Tiene que aparecer una línea con `ready for connections` **y** `port: 3306`. Entonces pulsa `Ctrl+C`.
Antes sale otra línea parecida con `port: 0`: es un arranque interno de inicialización y todavía **no** está listo.

### 3. Introducir el `.sql` dentro del MySQL dockerizado

Elige **una** de las dos formas.

**Forma A: enviar el fichero desde tu máquina al contenedor**

Linux / Mac / Git Bash:

```bash
docker exec -i guestbook-db mysql -uroot -pRootPass_2026 < guestbook.sql
```
```
docker exec -i guestbook-db sh -c 'exec mysql -u root -p"$MYSQL_ROOT_PASSWORD"' < guestbook.sql
```

PowerShell (no admite `<`):

```powershell
Get-Content guestbook.sql | docker exec -i guestbook-db mysql -uroot -pRootPass_2026
```

**Forma B: copiar el fichero dentro del contenedor y ejecutarlo desde el cliente MySQL** (funciona en cualquier sistema)

```bash
docker cp guestbook.sql guestbook-db:/tmp/guestbook.sql
docker exec -it guestbook-db mysql -uroot -pRootPass_2026
```

Ya dentro de MySQL:

```sql
source /tmp/guestbook.sql
SHOW DATABASES;
exit
```

**Comprobar que se ha creado la base de datos y la tabla:**

```bash
docker exec -it guestbook-db mysql -uroot -pRootPass_2026 -e "SHOW DATABASES; DESCRIBE guestbook_db.messages;"
```

> ℹ️ El aviso `mysql: [Warning] Using a password on the command line interface can be insecure.` es normal.
> ℹ️ Importa el `.sql` **una sola vez**. Si lo repites, verás el error `database exists`, que solo indica que ya estaba cargado.

### 4. Construir la imagen de la app

```bash
docker build -t guestbook-app .
docker images | grep guestbook-app
```

### 5. Lanzar la app

```bash
docker run -d --name guestbook-app --network guestbook-net -p 8080:80 \
  -e DB_HOST=guestbook-db \
  -e DB_NAME=guestbook_db \
  -e DB_USER=root \
  -e DB_PASSWORD=RootPass_2026 \
  guestbook-app
```

`DB_HOST=guestbook-db` es el **nombre del contenedor** de MySQL: Docker lo resuelve dentro de la red `guestbook-net`.

### 6. Probar la aplicación

Navegador: **http://localhost:8080**

> Si lo haces en una EC2: `http://IP_PUBLICA_EC2:8080` y abre el puerto **8080** en el Security Group.

Desde terminal:

```bash
# Enviar un mensaje
curl -i --data-urlencode "name=Prueba" \
        --data-urlencode "message=Prueba desde Docker" \
        http://localhost:8080/submit.php

# Leer los mensajes (JSON)
curl http://localhost:8080/fetch.php

# Ver los datos directamente en MySQL
docker exec -it guestbook-db mysql -uroot -pRootPass_2026 -e "SELECT * FROM guestbook_db.messages;"
```

Respuesta esperada de `submit.php`: `{"success":true}`

### 7. Comandos útiles

```bash
docker ps                       # contenedores en marcha
docker logs guestbook-app       # logs de Apache/PHP
docker logs guestbook-db        # logs de MySQL
docker exec -it guestbook-app bash    # entrar en el contenedor de la app
```

### 8. Limpiar (antes de pasar a Docker Compose)

```bash
docker rm -f guestbook-app guestbook-db
docker network rm guestbook-net
docker volume rm guestbook-data
```

---

## Parte 2: Docker Compose

Con Compose no hace falta crear la red, el volumen ni importar el `.sql` a mano:

- Compose crea automáticamente una **red** donde cada servicio se llama por su nombre (`db`, `app`).
- El `guestbook.sql` se monta en `/docker-entrypoint-initdb.d/` y MySQL lo **ejecuta solo** la primera vez que arranca con el volumen vacío.
- Con el `healthcheck` y `depends_on: condition: service_healthy`, la app **espera** a que MySQL esté listo.

### 1. Levantar todo

```bash
docker compose up -d --build
```

### 2. Comprobar

```bash
docker compose ps
```

El servicio `db` debe aparecer como **`(healthy)`** y `app` como `Up`.

Comprobar que el `.sql` se ha ejecutado:

```bash
docker compose logs db | grep docker-entrypoint-initdb.d
```

Debe aparecer: `running /docker-entrypoint-initdb.d/01-guestbook.sql`

### 3. Probar la aplicación

Navegador: **http://localhost:8080**

```bash
curl -i --data-urlencode "name=Prueba" \
        --data-urlencode "message=Prueba desde Docker Compose" \
        http://localhost:8080/submit.php

curl http://localhost:8080/fetch.php

docker compose exec db mysql -uroot -pRootPass_2026 -e "SELECT * FROM guestbook_db.messages;"
```

### 4. Comandos útiles

```bash
docker compose logs -f          # logs de todos los servicios
docker compose logs -f app      # logs solo de la app
docker compose exec app bash    # entrar en el contenedor de la app
docker compose exec db mysql -uroot -pRootPass_2026    # cliente MySQL
docker compose restart app      # reiniciar la app
```

### 5. Parar y borrar

```bash
docker compose down        # para y borra contenedores y red; MANTIENE los datos
docker compose down -v     # borra también el volumen; en el próximo "up" se vuelve a cargar el .sql
```

> ⚠️ El `.sql` de `/docker-entrypoint-initdb.d/` **solo se ejecuta si el volumen está vacío**. Si cambias `guestbook.sql`, haz `docker compose down -v` y vuelve a levantar.

---

## Comparativa: `docker run` vs Docker Compose

| Tarea | Contenedores sueltos | Docker Compose |
|---|---|---|
| Red | `docker network create` | Automática |
| Volumen | `docker volume create` | Declarado en `volumes:` |
| Cargar `guestbook.sql` | A mano (`docker exec` / `docker cp` + `source`) | Automático (`docker-entrypoint-initdb.d`) |
| Esperar a MySQL | Mirando `docker logs` | `healthcheck` + `depends_on` |
| Nombre del host de MySQL | `guestbook-db` (nombre del contenedor) | `db` (nombre del servicio) |
| Arrancar todo | 2 × `docker run` + `docker build` | `docker compose up -d --build` |
| Borrar todo | `docker rm`, `network rm`, `volume rm` | `docker compose down -v` |

---

## Problemas frecuentes

| Error | Causa | Solución |
|---|---|---|
| `Database connection failed: SQLSTATE[HY000] [2002] Connection refused` | MySQL todavía arrancando | Espera a `ready for connections ... port: 3306` y recarga |
| `SQLSTATE[HY000] [2002] php_network_getaddresses: getaddrinfo ... failed` | `DB_HOST` mal escrito o la app no está en la misma red | Revisa `DB_HOST` y `--network guestbook-net` |
| `SQLSTATE[HY000] [1049] Unknown database 'guestbook_db'` | No se ha importado el `.sql` | Repite el paso 3 de la Parte 1 / `docker compose down -v` y `up` |
| `SQLSTATE[HY000] [1045] Access denied for user 'root'` | Contraseña distinta en app y MySQL | `DB_PASSWORD` debe coincidir con `MYSQL_ROOT_PASSWORD` |
| `ERROR 1007: Can't create database 'guestbook_db'; database exists` | El `.sql` ya se había importado | Nada que hacer: ya está cargado |
| `Bind for 0.0.0.0:8080 failed: port is already allocated` | El puerto 8080 está ocupado | Usa otro puerto: `-p 8081:80` o `"8081:80"` en el Compose |
| `Conflict. The container name "/guestbook-db" is already in use` | Quedó un contenedor de una prueba anterior | `docker rm -f guestbook-db` |
| Los cambios en `guestbook.sql` no se aplican con Compose | El volumen ya tenía datos | `docker compose down -v` y `docker compose up -d` |

---

## Nota de seguridad

Para simplificar, la app se conecta a MySQL como `root` (igual que el `config.php` original) y las contraseñas están escritas en los comandos y en el `docker-compose.yml`. En un entorno real conviene:

- Crear un usuario de MySQL propio con permisos solo sobre `guestbook_db`.
- Guardar las contraseñas en un fichero `.env` (fuera de Git) o en un gestor de secretos.
- No publicar el puerto 3306 de MySQL al exterior (en este ejemplo no se publica).
