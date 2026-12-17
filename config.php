<?php
// Database configuration
// Lee la conexión de variables de entorno (docker run -e ... / docker-compose.yml).
// Si no existen, usa los valores de siempre (instalación clásica en EC2).
$host     = getenv('DB_HOST')     ?: 'localhost';
$dbname   = getenv('DB_NAME')     ?: 'guestbook_db';
$username = getenv('DB_USER')     ?: 'root';
$password = getenv('DB_PASSWORD') ?: '';
?>
