<?php
// Authentifizierungs-Modul für Admin-Bereich
session_start();

// Passwort kommt aus der Umgebung des Containers, nie aus dem (öffentlichen) Repo.
// Ohne ADMIN_PASSWORD ist kein Login möglich.
function passwordMatches($password) {
    $expected = getenv('ADMIN_PASSWORD');
    if ($expected === false || $expected === '') {
        error_log('ADMIN_PASSWORD ist nicht gesetzt, Admin-Login ist deaktiviert');
        return false;
    }
    return is_string($password) && hash_equals($expected, $password);
}

// Prüfen ob Benutzer eingeloggt ist
function isLoggedIn() {
    return isset($_SESSION['admin_logged_in']) && $_SESSION['admin_logged_in'] === true;
}

// Login-Funktion
function login($password) {
    if (passwordMatches($password)) {
        session_regenerate_id(true);
        $_SESSION['admin_logged_in'] = true;
        $_SESSION['login_time'] = time();
        return true;
    }
    return false;
}

// Logout-Funktion
function logout() {
    $_SESSION = array();
    session_destroy();
}

// Login-Seite erzwingen (für HTML-Seiten)
function requireLogin() {
    if (!isLoggedIn()) {
        header('Location: /login.html?redirect=' . urlencode($_SERVER['REQUEST_URI']));
        exit();
    }
}

// API-Authentifizierung prüfen (für POST, PUT, DELETE)
function requireApiAuth() {
    // Session-basiert
    if (isLoggedIn()) {
        return true;
    }

    // HTTP Basic Auth als Fallback
    if (isset($_SERVER['PHP_AUTH_PW']) && passwordMatches($_SERVER['PHP_AUTH_PW'])) {
        return true;
    }

    // Fehler zurückgeben
    http_response_code(401);
    header('WWW-Authenticate: Basic realm="Admin API"');
    echo json_encode(['error' => 'Authentifizierung erforderlich']);
    exit();
}
