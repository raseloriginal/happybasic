<?php

declare(strict_types=1);

use App\Controllers\PanelAuthController;
use App\Controllers\Partner\AnalyticsController;
use App\Controllers\Partner\AttendanceController;
use App\Controllers\Partner\BankController;
use App\Controllers\Partner\CompanyLedgerController;
use App\Controllers\Partner\DamageController;
use App\Controllers\Partner\DashboardController;
use App\Controllers\Partner\DayClosingController;
use App\Controllers\Partner\DeliveryManController;
use App\Controllers\Partner\DsrMonitorController;
use App\Controllers\Partner\DueController;
use App\Controllers\Partner\LiveController;
use App\Controllers\Partner\LotController;
use App\Controllers\Partner\OrderController;
use App\Controllers\Partner\ProductController;
use App\Controllers\Partner\ReadySellController;
use App\Controllers\Partner\SettingsController;
use App\Controllers\Partner\SettlementController;
use App\Controllers\Partner\StockController;
use App\Controllers\Partner\TripController;
use App\Middleware\CsrfMiddleware;
use App\Middleware\PartnerAuthMiddleware;
use Core\Router;

/** @var Router $router */

$router->group(['prefix' => 'partner', 'middleware' => [CsrfMiddleware::class]], static function (Router $router): void {
    $router->get('/login', [PanelAuthController::class, 'showPartner'])->name('partner.login');
    $router->post('/login', [PanelAuthController::class, 'partnerLogin']);
    $router->post('/logout', [PanelAuthController::class, 'partnerLogout'])->name('partner.logout');

    $router->group(['middleware' => [PartnerAuthMiddleware::class]], static function (Router $router): void {
        $router->get('/', [DashboardController::class, 'index'])->name('partner.index');
        $router->get('/dashboard', [DashboardController::class, 'index'])->name('partner.dashboard');

        $router->get('/analytics', [AnalyticsController::class, 'index'])->name('partner.analytics');

        $router->get('/trips', [TripController::class, 'index'])->name('partner.trips');
        $router->get('/trips/planner', [TripController::class, 'planner']);
        $router->post('/trips', [TripController::class, 'store']);
        $router->get('/trips/{id:\d+}', [TripController::class, 'show']);
        $router->post('/trips/{id:\d+}/items', [TripController::class, 'addItem']);
        $router->patch('/trips/{id:\d+}/items/{product:\d+}', [TripController::class, 'updateItem']);
        $router->delete('/trips/{id:\d+}/items/{product:\d+}', [TripController::class, 'removeItem']);
        $router->delete('/trips/{id:\d+}/srs/{sr:\d+}', [TripController::class, 'removeSr']);
        $router->delete('/trips/{id:\d+}', [TripController::class, 'destroy']);
        $router->post('/trips/{id:\d+}/dispatch', [TripController::class, 'dispatch']);
        $router->post('/trips/{id:\d+}/undo-dispatch', [TripController::class, 'undoDispatch']);

        $router->get('/settlements', [SettlementController::class, 'index'])->name('partner.settlements');
        $router->post('/settlements/{id:\d+}/approve', [SettlementController::class, 'approve']);
        $router->post('/settlements/{id:\d+}/send-back', [SettlementController::class, 'sendBack']);
        $router->post('/settlements/{id:\d+}/expenses', [SettlementController::class, 'addExpense']);
        $router->delete('/settlements/{id:\d+}/expenses/{expense:\d+}', [SettlementController::class, 'deleteExpense']);

        $router->get('/day-closing', [DayClosingController::class, 'index'])->name('partner.day-closing');
        $router->post('/day-closing/close', [DayClosingController::class, 'close']);
        $router->post('/day-closing/reopen', [DayClosingController::class, 'reopen']);

        $router->get('/lots', [LotController::class, 'index'])->name('partner.lots');
        $router->post('/lots', [LotController::class, 'store']);
        $router->post('/lots/{id:\d+}', [LotController::class, 'update']);
        $router->delete('/lots/{id:\d+}', [LotController::class, 'destroy']);

        $router->get('/products', [ProductController::class, 'index'])->name('partner.products');
        $router->post('/products', [ProductController::class, 'store']);
        $router->post('/products/bulk', [ProductController::class, 'bulk']);
        $router->get('/products/{id}/history', [ProductController::class, 'history']);
        $router->post('/products/{id:\d+}/image', [ProductController::class, 'image']);
        $router->post('/products/{id:\d+}', [ProductController::class, 'update']);
        $router->post('/products/{id:\d+}/toggle', [ProductController::class, 'toggle']);        $router->delete('/products/{id:\d+}', [ProductController::class, 'destroy']);

        $router->get('/company-ledger', [CompanyLedgerController::class, 'index'])->name('partner.company-ledger');
        $router->post('/company-ledger', [CompanyLedgerController::class, 'store']);
        $router->delete('/company-ledger/{id:\d+}', [CompanyLedgerController::class, 'destroy']);

        $router->get('/orders', [OrderController::class, 'index'])->name('partner.orders');
        $router->post('/orders/{id:\d+}/cancel', [OrderController::class, 'cancel']);
        $router->get('/orders/{id:\d+}/catalog', [OrderController::class, 'catalog']);
        $router->put('/orders/{id:\d+}', [OrderController::class, 'update']);
        $router->post('/orders/{id:\d+}/restore', [OrderController::class, 'restore']);
        $router->delete('/orders/{id:\d+}', [OrderController::class, 'destroy']);
        $router->delete('/orders/{id:\d+}/ready-sale', [OrderController::class, 'deleteReadySale']);

        $router->get('/stock', [StockController::class, 'index'])->name('partner.stock');
        $router->get('/damage', [DamageController::class, 'index'])->name('partner.damage');
        $router->get('/bank', [BankController::class, 'index'])->name('partner.bank');
        $router->get('/ready-sell', [ReadySellController::class, 'index'])->name('partner.ready-sell');
        $router->get('/ready-sell/shops', [ReadySellController::class, 'shops']);
        $router->post('/ready-sell/shops', [ReadySellController::class, 'storeShop']);
        $router->post('/ready-sell', [ReadySellController::class, 'store']);
        $router->get('/ready-sell/{id:\d+}/invoice', [ReadySellController::class, 'invoice']);
        $router->get('/settings', [SettingsController::class, 'index'])->name('partner.settings');
        $router->post('/settings/info', [SettingsController::class, 'saveInfo']);
        $router->post('/settings/companies/{id:\d+}/toggle', [SettingsController::class, 'toggleCompany']);

        $router->get('/live', [LiveController::class, 'index'])->name('partner.live');
        $router->get('/live/channels', [LiveController::class, 'channels']);
        $router->get('/live/team', [LiveController::class, 'team']);
        $router->get('/live/{id:-?\d+}/route', [LiveController::class, 'route']);

        $router->get('/dues', [DueController::class, 'index'])->name('partner.dues');
        $router->post('/dues/settings', [DueController::class, 'settings']);
        $router->post('/dues/limits/{retailer:\d+}', [DueController::class, 'shopLimit']);
        $router->post('/dues/shops/{retailer:\d+}/collect', [DueController::class, 'collectShop']);
        $router->get('/due-requests', [DueController::class, 'requests']);
        $router->post('/due-requests/{id:\d+}/approve', [DueController::class, 'approveRequest']);
        $router->post('/due-requests/{id:\d+}/reject', [DueController::class, 'rejectRequest']);
        $router->post('/dues/{id:\d+}/approve', [DueController::class, 'approve']);
        $router->post('/dues/{id:\d+}/collect', [DueController::class, 'collect']);
        $router->post('/dues/{id:\d+}/return', [DueController::class, 'takeBack']);
        $router->post('/dues/{id:\d+}/undo', [DueController::class, 'undo']);

        $router->get('/attendance', [AttendanceController::class, 'index'])->name('partner.attendance');
        $router->post('/attendance/settings', [AttendanceController::class, 'save']);
        $router->post('/attendance/regenerate', [AttendanceController::class, 'regenerate']);

        $router->get('/dsr-monitor', [DsrMonitorController::class, 'index'])->name('partner.dsr-monitor');
        $router->post('/dsr-monitor/{id:\d+}/entries', [DsrMonitorController::class, 'addEntry']);
        $router->post('/dsr-monitor/{id:\d+}/days', [DsrMonitorController::class, 'setDay']);
        $router->delete('/dsr-monitor/entries/{kind}/{entry:\d+}', [DsrMonitorController::class, 'destroyEntry']);

        $router->get('/delivery-men', [DeliveryManController::class, 'index'])->name('partner.delivery-men');
        $router->post('/delivery-men', [DeliveryManController::class, 'store']);
        $router->put('/delivery-men/{id:\d+}', [DeliveryManController::class, 'update']);
        $router->patch('/delivery-men/{id:\d+}/status', [DeliveryManController::class, 'status']);
        $router->post('/delivery-men/{id:\d+}/password', [DeliveryManController::class, 'resetPassword']);
        $router->post('/delivery-men/{id:\d+}/photo', [DeliveryManController::class, 'photo']);
        $router->delete('/delivery-men/{id:\d+}', [DeliveryManController::class, 'destroy']);
    });
});
