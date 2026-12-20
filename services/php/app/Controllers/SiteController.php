<?php

declare(strict_types=1);

namespace App\Controllers;

use Core\Controller;
use Core\Response;

/** Public website (landing, privacy, terms, data deletion, contact): the design's own pages, served as designed. */
final class SiteController extends Controller
{
    private const PAGES = ['home', 'privacy', 'terms', 'data-deletion', 'contact'];

    public function home(): Response
    {
        return $this->page('home');
    }

    public function privacy(): Response
    {
        return $this->page('privacy');
    }

    public function terms(): Response
    {
        return $this->page('terms');
    }

    public function dataDeletion(): Response
    {
        return $this->page('data-deletion');
    }

    public function contact(): Response
    {
        return $this->page('contact');
    }

    private function page(string $name): Response
    {
        $file = base_path("resources/site/{$name}.html");
        if (!in_array($name, self::PAGES, true) || !is_file($file)) {
            return Response::html('Not found', 404);
        }
        $html = str_replace('__BASE__', rtrim(url('/'), '/'), (string) file_get_contents($file));

        return Response::html($html, 200, ['Cache-Control' => 'public, max-age=300']);
    }
}
