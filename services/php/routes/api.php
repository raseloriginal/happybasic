<?php

declare(strict_types=1);

use App\Controllers\Api\AppReleaseController;
use App\Controllers\Api\AuthController;
use App\Controllers\Api\DsrApiController;
use App\Controllers\Api\ExternalRetailerController;
use App\Controllers\Api\PartnerApiController;
use App\Controllers\Api\RetailerApiController;
use App\Controllers\Api\RtcController;
use App\Controllers\Api\SrController;
use App\Controllers\Dsr\AttendanceController as DsrAttendance;
use App\Controllers\Dsr\DeliveryController as DsrDelivery;
use App\Controllers\Dsr\ExpenseController as DsrExpense;
use App\Controllers\Dsr\SettlementController as DsrSettlement;
use App\Controllers\Dsr\TrackController as DsrTrack;
use App\Controllers\Partner\CompanyLedgerController as PartnerLedger;
use App\Controllers\Partner\DayClosingController as PartnerClosing;
use App\Controllers\Partner\DeliveryManController as PartnerDm;
use App\Controllers\Partner\DsrMonitorController as PartnerDmMonth;
use App\Controllers\Partner\DueController as PartnerDue;
use App\Controllers\Partner\LotController as PartnerLot;
use App\Controllers\Partner\OrderController as PartnerOrder;
use App\Controllers\Partner\ProductController as PartnerProduct;
use App\Controllers\Partner\ReadySellController as PartnerReady;
use App\Controllers\Partner\SettingsController as PartnerSettings;
use App\Controllers\Partner\SettlementController as PartnerSettlement;
use App\Controllers\Partner\TripController as PartnerTrip;
use App\Controllers\Sr\OrderController as SrOrder;
use App\Controllers\Sr\ProfileController as SrProfile;
use App\Middleware\ApiAuthMiddleware;
use App\Middleware\ApiMiddleware;
use App\Middleware\DsrAuthMiddleware;
use App\Middleware\ExternalApiMiddleware;
use App\Middleware\IdempotencyMiddleware;
use App\Middleware\PartnerAuthMiddleware;
use App\Middleware\RetailerAuthMiddleware;
use App\Middleware\SrAuthMiddleware;
use Core\Router;

/**
 * Mobile app API — /api/v1. Bearer-token auth (no cookies, no CSRF).
 * Writes accept an `X-Op-Id` header: a retried / offline-queued write runs at most once.
 * Business rules are the web panels' own (same models), so app and web can never disagree.
 *
 * @var Router $router
 */
$router->group(['prefix' => 'api/v1', 'middleware' => [ApiMiddleware::class]], static function (Router $router): void {
    // Public
    $router->get('/ping', static fn() => \Core\Response::json(['ok' => true, 'time' => time()]));
    $router->get('/app/version', [AppReleaseController::class, 'latest']);
    $router->post('/auth/login', [AuthController::class, 'login']);
    $router->post('/auth/lookup', [AuthController::class, 'lookup']);

    // Server-to-server (Egglaand): API key instead of a login
    $router->group(['prefix' => 'external', 'middleware' => [ExternalApiMiddleware::class]], static function (Router $router): void {
        $router->get('/retailers', [ExternalRetailerController::class, 'index']);
        $router->post('/retailers', [ExternalRetailerController::class, 'store']);
        $router->get('/retailers/{id:\d+}', [ExternalRetailerController::class, 'show']);
        $router->post('/retailers/{id:\d+}', [ExternalRetailerController::class, 'update']);
    });

    // Any signed-in role
    $router->group(['middleware' => [ApiAuthMiddleware::class]], static function (Router $router): void {
        $router->get('/auth/me', [AuthController::class, 'me']);
        $router->post('/auth/logout', [AuthController::class, 'logout']);
        $router->post('/auth/password', [AuthController::class, 'password']);
        $router->post('/device', [AuthController::class, 'device']);
        $router->get('/auth/channels', [AuthController::class, 'channels']);

        // Instant Talk: the app answers an admin's live-voice call (any role).
        $router->get('/rtc/config', [RtcController::class, 'config']);
        $router->post('/rtc/signal', [RtcController::class, 'signal']);
    });

    // SR
    $router->group(['prefix' => 'sr', 'middleware' => [SrAuthMiddleware::class, IdempotencyMiddleware::class]], static function (Router $router): void {
        $router->get('/bootstrap', [SrController::class, 'bootstrap']);
        $router->get('/dashboard', [SrController::class, 'dashboard']);
        $router->get('/history', [SrController::class, 'history']);
        $router->get('/profile', [SrController::class, 'profile']);
        $router->get('/notifications', [SrController::class, 'notifications']);
        $router->post('/notifications/seen', [SrController::class, 'markSeen']);
        $router->post('/profile/photo', [SrProfile::class, 'photo']);
        $router->post('/track', [SrController::class, 'track']);

        $router->get('/retailers', [SrOrder::class, 'retailers']);
        $router->post('/retailers', [SrOrder::class, 'storeRetailer']);
        $router->post('/retailers/{id:\d+}', [SrOrder::class, 'updateRetailer']);
        $router->get('/orders/today', [SrOrder::class, 'day']);
        $router->post('/orders', [SrOrder::class, 'store']);
        $router->put('/orders/{id:\d+}', [SrOrder::class, 'update']);
        $router->delete('/orders/{id:\d+}', [SrOrder::class, 'destroy']);
        $router->post('/orders/complete', [SrOrder::class, 'complete']);
        $router->post('/orders/reopen', [SrOrder::class, 'reopen']);
    });

    // DSR
    $router->group(['prefix' => 'dsr', 'middleware' => [DsrAuthMiddleware::class, IdempotencyMiddleware::class]], static function (Router $router): void {
        $router->get('/dashboard', [DsrApiController::class, 'dashboard']);
        $router->get('/delivery', [DsrApiController::class, 'delivery']);
        $router->get('/van-stock', [DsrApiController::class, 'vanStock']);
        $router->get('/expenses', [DsrApiController::class, 'expenses']);
        $router->get('/settlement', [DsrApiController::class, 'settlement']);
        $router->get('/attendance', [DsrApiController::class, 'attendance']);

        $router->get('/delivery/state', [DsrDelivery::class, 'state']);
        $router->get('/retailers', [DsrDelivery::class, 'retailers']);
        $router->post('/stops/{retailer:\d+}', [DsrDelivery::class, 'saveStop']);
        $router->post('/stops/{retailer:\d+}/reset', [DsrDelivery::class, 'resetStop']);
        $router->post('/stops/{retailer:\d+}/returned', [DsrDelivery::class, 'returned']);
        $router->post('/stops/{retailer:\d+}/due-request', [DsrDelivery::class, 'askDue']);
        $router->post('/damages', [DsrDelivery::class, 'saveDamages']);
        $router->post('/ready-sales', [DsrDelivery::class, 'readySale']);
        $router->delete('/ready-sales/{id:\d+}', [DsrDelivery::class, 'deleteReadySale']);

        $router->post('/attendance', [DsrAttendance::class, 'checkIn']);
        $router->post('/track', [DsrTrack::class, 'store']);
        $router->post('/expenses', [DsrExpense::class, 'store']);
        $router->delete('/expenses/{id:\d+}', [DsrExpense::class, 'destroy']);
        $router->post('/settlement', [DsrSettlement::class, 'submit']);
    });

    // Partner: reads are PartnerApiController, writes are the web panel's own actions
    $router->group(['prefix' => 'partner', 'middleware' => [PartnerAuthMiddleware::class, IdempotencyMiddleware::class]], static function (Router $router): void {
        $router->get('/home', [PartnerApiController::class, 'home']);

        $router->get('/trips', [PartnerApiController::class, 'trips']);
        $router->get('/trips/planner', [PartnerTrip::class, 'planner']);
        $router->post('/trips', [PartnerTrip::class, 'store']);
        $router->get('/trips/{id:\d+}', [PartnerTrip::class, 'show']);
        $router->post('/trips/{id:\d+}/check-all', [PartnerApiController::class, 'checkAll']);
        $router->post('/trips/{id:\d+}/items', [PartnerTrip::class, 'addItem']);
        $router->put('/trips/{id:\d+}/items/{product:\d+}', [PartnerTrip::class, 'updateItem']);
        $router->delete('/trips/{id:\d+}/items/{product:\d+}', [PartnerTrip::class, 'removeItem']);
        $router->delete('/trips/{id:\d+}/srs/{sr:\d+}', [PartnerTrip::class, 'removeSr']);
        $router->delete('/trips/{id:\d+}', [PartnerTrip::class, 'destroy']);
        $router->post('/trips/{id:\d+}/dispatch', [PartnerTrip::class, 'dispatch']);
        $router->post('/trips/{id:\d+}/undo-dispatch', [PartnerTrip::class, 'undoDispatch']);

        $router->get('/settlements', [PartnerApiController::class, 'settlements']);
        $router->post('/settlements/{id:\d+}/approve', [PartnerSettlement::class, 'approve']);
        $router->post('/settlements/{id:\d+}/send-back', [PartnerSettlement::class, 'sendBack']);
        $router->post('/settlements/{id:\d+}/expenses', [PartnerSettlement::class, 'addExpense']);
        $router->delete('/settlements/{id:\d+}/expenses/{expense:\d+}', [PartnerSettlement::class, 'deleteExpense']);

        $router->get('/day-closing', [PartnerApiController::class, 'dayClosing']);
        $router->post('/day-closing/close', [PartnerClosing::class, 'close']);
        $router->post('/day-closing/reopen', [PartnerClosing::class, 'reopen']);

        $router->get('/orders', [PartnerApiController::class, 'orders']);
        $router->get('/shops/{retailer:\d+}/orders', [PartnerApiController::class, 'shopOrders']);
        $router->post('/orders/{id:\d+}/cancel', [PartnerOrder::class, 'cancel']);
        $router->post('/orders/{id:\d+}/restore', [PartnerOrder::class, 'restore']);

        $router->get('/products', [PartnerApiController::class, 'products']);
        $router->post('/products', [PartnerProduct::class, 'store']);
        $router->post('/products/{id:\d+}', [PartnerProduct::class, 'update']);
        $router->post('/products/{id:\d+}/toggle', [PartnerProduct::class, 'toggle']);
        $router->get('/products/{id:\d+}/stock', [PartnerApiController::class, 'stockBook']);

        $router->get('/lots', [PartnerApiController::class, 'lots']);
        $router->post('/lots', [PartnerLot::class, 'store']);
        $router->get('/damage', [PartnerApiController::class, 'damage']);
        $router->get('/expenses', [PartnerApiController::class, 'expenses']);

        $router->get('/bank', [PartnerApiController::class, 'bank']);
        $router->get('/bank/statement', [PartnerApiController::class, 'statement']);
        $router->post('/bank', [PartnerLedger::class, 'store']);

        $router->get('/ready-sell', [PartnerApiController::class, 'readySell']);
        $router->get('/ready-sell/shops', [PartnerReady::class, 'shops']);
        $router->post('/ready-sell/shops', [PartnerReady::class, 'storeShop']);
        $router->post('/ready-sell', [PartnerReady::class, 'store']);

        $router->get('/dues', [PartnerApiController::class, 'dues']);
        $router->post('/dues/settings', [PartnerDue::class, 'settings']);
        $router->post('/dues/{id:\d+}/approve', [PartnerDue::class, 'approve']);
        $router->post('/dues/shops/{retailer:\d+}/collect', [PartnerDue::class, 'collectShop']);
        $router->post('/due-requests/{id:\d+}/approve', [PartnerDue::class, 'approveRequest']);
        $router->post('/due-requests/{id:\d+}/reject', [PartnerDue::class, 'rejectRequest']);

        $router->get('/delivery-men', [PartnerApiController::class, 'deliveryMen']);
        $router->get('/delivery-men/{id:\d+}/ledger', [PartnerApiController::class, 'dmLedger']);
        $router->post('/delivery-men', [PartnerDm::class, 'store']);
        $router->post('/delivery-men/{id:\d+}/entries', [PartnerDmMonth::class, 'addEntry']);
        $router->post('/delivery-men/{id:\d+}/days', [PartnerDmMonth::class, 'setDay']);

        $router->get('/settings', [PartnerApiController::class, 'settings']);
        $router->post('/settings/info', [PartnerSettings::class, 'saveInfo']);
        $router->post('/settings/companies/{id:\d+}/toggle', [PartnerSettings::class, 'toggleCompany']);
    });

    // Retailer (shop)
    $router->group(['prefix' => 'retailer', 'middleware' => [RetailerAuthMiddleware::class]], static function (Router $router): void {
        $router->get('/today', [RetailerApiController::class, 'today']);
        $router->get('/history', [RetailerApiController::class, 'history']);
        $router->get('/day', [RetailerApiController::class, 'day']);
        $router->get('/notifications', [RetailerApiController::class, 'notifications']);
        $router->post('/notifications/seen', [RetailerApiController::class, 'markSeen']);
    });
});
