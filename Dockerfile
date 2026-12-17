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
