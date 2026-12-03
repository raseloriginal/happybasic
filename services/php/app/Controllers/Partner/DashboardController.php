<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use Core\Response;

/** The partner panel has no dashboard any more: old links and bookmarks open the memo page. */
final class DashboardController extends PartnerController
{
    public function index(): Response
    {
        return Response::redirect('/partner/orders');
    }
}
