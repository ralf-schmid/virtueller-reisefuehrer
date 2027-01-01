# Multi-stage Dockerfile für virtuelle Stadtführungen
FROM php:8.4-apache AS production

# Metadata
LABEL maintainer="Virtual City Tours"
LABEL description="Mobile Web-App für virtuelle Stadtführungen mit Geolokation"

# System-Pakete aktualisieren
RUN apt-get update && apt-get install -y \
    libzip-dev \
    zip \
    unzip \
    && docker-php-ext-install zip \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Apache mod_rewrite und mod_headers aktivieren
RUN a2enmod rewrite headers

# PHP Konfiguration
RUN { \
        echo "log_errors = On"; \
        echo "error_log = /var/log/php_errors.log"; \
        echo "display_errors = Off"; \
        echo "display_startup_errors = Off"; \
        echo "error_reporting = E_ALL"; \
    } > /usr/local/etc/php/conf.d/error-logging.ini

# Härtung PHP2Shell (CVE-2026-109618/-109619): Upload-Progress abschalten (wird nicht genutzt).
# Build abbrechen, falls das Basis-Image noch eine ungepatchte PHP-Version liefert:
#   8.4.27 fixt CVE-2026-109618/-109619 (PHP2Shell)
#   8.4.28 fixt u. a. Session-RCE CVE-2026-126714/-115560 (App nutzt Sessions)
# Image immer mit --pull bauen, sonst bleibt ein alter php:8.4-apache-Layer im Cache.
RUN { \
        echo "session.upload_progress.enabled = Off"; \
        echo "session.use_strict_mode = On"; \
        echo "session.cookie_httponly = On"; \
        echo "session.cookie_samesite = Lax"; \
    } > /usr/local/etc/php/conf.d/security.ini \
    && php -r 'exit(version_compare(PHP_VERSION, "8.4.28", "<") ? 1 : 0);' \
    || (echo "PHP $(php -r 'echo PHP_VERSION;') ist verwundbar (CVE-2026-126714/-115560), mind. 8.4.28 nötig – mit --pull neu bauen" && exit 1)

# Apache-Konfiguration: AllowOverride für .htaccess aktivieren
RUN echo '<Directory /var/www/html/>\n\
    Options FollowSymLinks\n\
    AllowOverride All\n\
    Require all granted\n\
</Directory>' > /etc/apache2/conf-available/docker-php.conf \
    && a2enconf docker-php

# Apache Logging in Dateien konfigurieren (nicht stdout/stderr)
RUN sed -i 's#ErrorLog /proc/self/fd/2#ErrorLog /var/log/apache2/error.log#g' /etc/apache2/apache2.conf \
    && sed -i 's#CustomLog /proc/self/fd/1#CustomLog /var/log/apache2/access.log#g' /etc/apache2/sites-available/000-default.conf \
    && sed -i 's#ErrorLog /proc/self/fd/2#ErrorLog /var/log/apache2/error.log#g' /etc/apache2/sites-available/000-default.conf

# Log-Verzeichnisse erstellen und Berechtigungen setzen
RUN mkdir -p /var/log/apache2 \
    && touch /var/log/php_errors.log \
    && chown -R www-data:www-data /var/log/apache2 /var/log/php_errors.log \
    && chmod 644 /var/log/php_errors.log

# Arbeitsverzeichnis setzen
WORKDIR /var/www/html

# Projektdateien kopieren
COPY public/ /var/www/html/
COPY api/ /var/www/html/api/
COPY data/ /var/www/html/data/

# tours.json initial erstellen falls nicht vorhanden
RUN if [ ! -f /var/www/html/data/tours.json ]; then \
        echo "[]" > /var/www/html/data/tours.json; \
    fi

# Berechtigungen setzen
RUN chown -R www-data:www-data /var/www/html \
    && chmod -R 755 /var/www/html \
    && chmod -R 777 /var/www/html/data \
    && chmod 666 /var/www/html/data/tours.json

# Port 80 freigeben
EXPOSE 80

# Apache im Vordergrund starten
CMD ["apache2-foreground"]
