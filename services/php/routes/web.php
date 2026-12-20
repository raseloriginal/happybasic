<?php

declare(strict_types=1);

use App\Controllers\Api\AppReleaseController;
use App\Controllers\AuthController;
use App\Controllers\HomeController;
use App\Controllers\SiteController;
use App\Middleware\CsrfMiddleware;
use App\Middleware\GuestMiddleware;
use Core\Router;

/** @var Router $router */

// Public pages
$router->get('/', [SiteController::class, 'home'])->name('home');
$router->get('/privacy', [SiteController::class, 'privacy']);
$router->get('/terms', [SiteController::class, 'terms']);
$router->get('/data-deletion', [SiteController::class, 'dataDeletion']);
$router->get('/contact', [SiteController::class, 'contact']);

// Health & Service endpoints
$router->get('/api/health', [HomeController::class, 'health'])->name('api.health');
$router->get('/app', [AppReleaseController::class, 'page'])->name('app.download');
$router->get('/app/download', [AppReleaseController::class, 'download']);
$router->get('/api/services/health', [HomeController::class, 'servicesHealth'])->name('api.services.health');

// User Auth pages (ready for backend phase)
$router->group(['middleware' => [GuestMiddleware::class, CsrfMiddleware::class]], static function (Router $router): void {
    $router->get('/login', [AuthController::class, 'showLogin'])->name('login');
    $router->post('/login', [AuthController::class, 'login']);
    $router->get('/register', [AuthController::class, 'showRegister'])->name('register');
    $router->post('/register', [AuthController::class, 'register']);
});

$router->post('/logout', [AuthController::class, 'logout'])
    ->middleware(CsrfMiddleware::class)
    ->name('logout');

// Admin routes (/admin/*)
require __DIR__ . '/admin.php';

// Partner routes (/partner/*)
require __DIR__ . '/partner.php';

// SR routes (/sr/*)
require __DIR__ . '/sr.php';

// DSR routes (/dsr/*)
require __DIR__ . '/dsr.php';

// Retailer routes (/retailer/*)
require __DIR__ . '/retailer.php';

// Mobile app API (/api/v1/*)
require __DIR__ . '/api.php';
