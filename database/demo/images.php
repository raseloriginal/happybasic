<?php

declare(strict_types=1);

/**
 * Demo pictures drawn with GD (no downloads): product packs, people, partner logos and challan photos.
 * Everything is drawn at 2x and scaled down so edges stay smooth.
 */
final class DemoImages
{
    private static ?string $font = null;

    private static function font(): ?string
    {
        if (self::$font !== null) {
            return self::$font ?: null;
        }
        foreach (['C:/Windows/Fonts/arialbd.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
            '/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf', '/usr/share/fonts/TTF/DejaVuSans-Bold.ttf'] as $f) {
            if (is_file($f)) {
                return self::$font = $f;
            }
        }
        self::$font = '';

        return null;
    }

    /** @return array{0:int,1:int,2:int} */
    private static function rgb(string $hex): array
    {
        $hex = ltrim($hex, '#');

        return [hexdec(substr($hex, 0, 2)), hexdec(substr($hex, 2, 2)), hexdec(substr($hex, 4, 2))];
    }

    private static function col(\GdImage $im, string $hex, int $alpha = 0): int
    {
        [$r, $g, $b] = self::rgb($hex);

        return imagecolorallocatealpha($im, $r, $g, $b, $alpha);
    }

    private static function mix(string $hex, string $with, float $t): string
    {
        $a = self::rgb($hex);
        $b = self::rgb($with);

        return sprintf('#%02X%02X%02X', ...array_map(static fn(int $i): int => (int) round($a[$i] + ($b[$i] - $a[$i]) * $t), [0, 1, 2]));
    }

    private static function canvas(int $w, int $h, string $bg): \GdImage
    {
        $im = imagecreatetruecolor($w, $h);
        imagealphablending($im, true);
        imagefilledrectangle($im, 0, 0, $w, $h, self::col($im, $bg));

        return $im;
    }

    private static function save(\GdImage $big, string $path, int $size): void
    {
        $out = imagecreatetruecolor($size, (int) round($size * imagesy($big) / imagesx($big)));
        imagecopyresampled($out, $big, 0, 0, 0, 0, imagesx($out), imagesy($out), imagesx($big), imagesy($big));
        if (!is_dir(dirname($path))) {
            mkdir(dirname($path), 0775, true);
        }
        str_ends_with($path, '.png') ? imagepng($out, $path, 6) : imagewebp($out, $path, 86);
    }

    private static function rrect(\GdImage $im, int $x1, int $y1, int $x2, int $y2, int $r, int $c): void
    {
        imagefilledrectangle($im, $x1 + $r, $y1, $x2 - $r, $y2, $c);
        imagefilledrectangle($im, $x1, $y1 + $r, $x2, $y2 - $r, $c);
        foreach ([[$x1 + $r, $y1 + $r], [$x2 - $r, $y1 + $r], [$x1 + $r, $y2 - $r], [$x2 - $r, $y2 - $r]] as [$cx, $cy]) {
            imagefilledellipse($im, $cx, $cy, $r * 2, $r * 2, $c);
        }
    }

    /** Text centred on $cx, shrunk until it fits $maxW. */
    private static function text(\GdImage $im, string $s, int $cx, int $cy, int $size, int $c, int $maxW): void
    {
        $f = self::font();
        if ($f === null) {
            $w = imagefontwidth(5) * strlen($s);
            imagestring($im, 5, (int) ($cx - $w / 2), $cy - 8, $s, $c);

            return;
        }
        do {
            $box = imagettfbbox($size, 0, $f, $s);
            $w = $box[2] - $box[0];
            $size -= 2;
        } while ($w > $maxW && $size > 10);
        $h = $box[1] - $box[7];
        imagettftext($im, $size + 2, 0, (int) ($cx - $w / 2 - $box[0]), (int) ($cy + $h / 2), $c, $f, $s);
    }

    /**
     * @param string $kind bottle|jerrycan|sack|packet|can|pet|tetra|jar|spray
     */
    public static function product(string $path, string $kind, string $brand, string $line1, string $line2): void
    {
        $S = 1200;
        $im = self::canvas($S, $S, self::mix($brand, '#FFFFFF', 0.9));
        // soft round backdrop + floor shadow
        imagefilledellipse($im, 600, 560, 980, 980, self::col($im, self::mix($brand, '#FFFFFF', 0.82)));
        imagefilledellipse($im, 600, 1080, 640, 70, self::col($im, '#000000', 105));

        $main = self::col($im, $brand);
        $dark = self::col($im, self::mix($brand, '#000000', 0.25));
        $light = self::col($im, self::mix($brand, '#FFFFFF', 0.35));
        $white = self::col($im, '#FFFFFF');
        $ink = self::col($im, '#1B2333');
        $shine = self::col($im, '#FFFFFF', 95);
        $label = [330, 560, 870, 820]; // x1,y1,x2,y2 of the white label

        switch ($kind) {
            case 'bottle': // oil / coconut oil bottle
                self::rrect($im, 520, 170, 680, 260, 16, $dark);              // cap
                imagefilledpolygon($im, [540, 255, 660, 255, 760, 400, 440, 400], $main);
                self::rrect($im, 400, 380, 800, 1050, 70, $main);
                imagefilledrectangle($im, 440, 420, 470, 1000, $shine);
                $label = [410, 560, 790, 860];
                break;
            case 'jerrycan': // 5 litre oil
                self::rrect($im, 300, 330, 900, 1050, 70, $main);
                self::rrect($im, 620, 220, 860, 330, 30, $main);            // handle block
                imagefilledrectangle($im, 650, 250, 830, 300, self::col($im, self::mix($brand, '#FFFFFF', 0.82)));
                self::rrect($im, 360, 230, 480, 340, 14, $dark);              // cap
                imagefilledrectangle($im, 330, 370, 360, 1000, $shine);
                $label = [340, 560, 860, 880];
                break;
            case 'sack': // flour / salt bag
                imagefilledpolygon($im, [330, 230, 870, 230, 910, 1040, 290, 1040], $main);
                imagefilledrectangle($im, 330, 220, 870, 270, $dark);
                for ($x = 340; $x < 870; $x += 40) {
                    imagefilledellipse($im, $x, 228, 26, 26, $dark);
                }
                imagefilledrectangle($im, 350, 300, 380, 1000, $shine);
                $label = [340, 520, 860, 860];
                break;
            case 'packet': // chanachur / chips
                imagefilledpolygon($im, [320, 200, 880, 200, 860, 1060, 340, 1060], $main);
                for ($x = 320; $x <= 880; $x += 28) {
                    imagefilledpolygon($im, [$x, 200, $x + 14, 175, $x + 28, 200], $main);
                    imagefilledpolygon($im, [$x + 20, 1060, $x + 34, 1085, $x + 48, 1060], $main);
                }
                imagefilledellipse($im, 600, 360, 260, 130, $light);
                $label = [360, 560, 840, 900];
                break;
            case 'can':
                self::rrect($im, 410, 230, 790, 1050, 40, $main);
                imagefilledellipse($im, 600, 240, 380, 70, self::col($im, '#C9CED8'));
                imagefilledellipse($im, 600, 240, 330, 50, self::col($im, '#AEB5C2'));
                imagefilledrectangle($im, 440, 290, 470, 1000, $shine);
                $label = [420, 520, 780, 820];
                break;
            case 'pet': // plastic drink bottle
                self::rrect($im, 545, 150, 655, 225, 12, $dark);
                imagefilledpolygon($im, [550, 220, 650, 220, 740, 380, 460, 380], self::col($im, self::mix($brand, '#FFFFFF', 0.55)));
                self::rrect($im, 450, 370, 750, 1060, 60, self::col($im, self::mix($brand, '#FFFFFF', 0.55)));
                imagefilledrectangle($im, 450, 540, 750, 860, $main);
                imagefilledrectangle($im, 480, 400, 505, 1010, $shine);
                $label = [455, 560, 745, 840];
                break;
            case 'tetra': // juice box
                imagefilledpolygon($im, [420, 240, 780, 240, 800, 300, 400, 300], $dark);
                self::rrect($im, 400, 290, 800, 1050, 18, $main);
                imagefilledrectangle($im, 690, 150, 712, 260, self::col($im, '#E8E8E8'));
                imagefilledellipse($im, 600, 400, 230, 150, self::col($im, '#FFC531'));
                imagefilledellipse($im, 650, 330, 70, 40, self::col($im, '#3BA55C'));
                $label = [410, 560, 790, 860];
                break;
            case 'jar': // spice / sauce jar
                self::rrect($im, 430, 260, 770, 380, 22, $dark);
                self::rrect($im, 380, 370, 820, 1050, 80, $main);
                imagefilledrectangle($im, 420, 420, 450, 1000, $shine);
                $label = [390, 560, 810, 870];
                break;
            case 'spray': // aerosol
                self::rrect($im, 520, 170, 680, 280, 20, $dark);
                self::rrect($im, 470, 270, 730, 330, 20, self::col($im, '#C9CED8'));
                self::rrect($im, 450, 320, 750, 1060, 60, $main);
                imagefilledrectangle($im, 480, 360, 505, 1010, $shine);
                $label = [455, 560, 745, 860];
                break;
        }

        [$x1, $y1, $x2, $y2] = $label;
        self::rrect($im, $x1, $y1, $x2, $y2, 24, $white);
        imagefilledrectangle($im, $x1, $y1 + 24, $x2, $y1 + 30, $main);
        $w = $x2 - $x1 - 40;
        self::text($im, $line1, (int) (($x1 + $x2) / 2), $y1 + (int) (($y2 - $y1) * 0.36), 64, $ink, $w);
        self::text($im, $line2, (int) (($x1 + $x2) / 2), $y1 + (int) (($y2 - $y1) * 0.72), 46, $main, $w);

        self::save($im, $path, 600);
    }

    /** Round portrait: coloured backdrop, head + shoulders silhouette. */
    public static function person(string $path, string $color, bool $cap = false): void
    {
        $im = self::canvas(800, 800, self::mix($color, '#FFFFFF', 0.78));
        $skin = self::col($im, '#C68B5E');
        $shirt = self::col($im, $color);
        imagefilledellipse($im, 400, 900, 720, 620, $shirt);           // shoulders
        imagefilledrectangle($im, 350, 520, 450, 620, $skin);           // neck
        imagefilledellipse($im, 400, 380, 290, 340, $skin);             // head
        imagefilledellipse($im, 400, 250, 290, 150, self::col($im, '#2A2320')); // hair
        if ($cap) {
            imagefilledellipse($im, 400, 240, 310, 170, self::col($im, self::mix($color, '#000000', 0.3)));
            imagefilledrectangle($im, 250, 245, 560, 275, self::col($im, self::mix($color, '#000000', 0.3)));
        }
        imagefilledpolygon($im, [340, 600, 400, 700, 460, 600], self::col($im, '#FFFFFF'));
        self::save($im, $path, 320);
    }

    public static function logo(string $path, string $color, string $letters): void
    {
        $im = self::canvas(600, 600, '#FFFFFF');
        self::rrect($im, 30, 30, 570, 570, 120, self::col($im, $color));
        imagefilledellipse($im, 470, 130, 160, 160, self::col($im, '#FFFFFF', 90));
        self::text($im, $letters, 300, 290, 190, self::col($im, '#FFFFFF'), 440);
        self::text($im, 'DISTRIBUTION', 300, 450, 40, self::col($im, '#FFFFFF', 30), 420);
        self::save($im, $path, 256);
    }

    /** A photographed paper challan. */
    public static function challan(string $path, string $company, string $no, string $date, array $rows): void
    {
        $im = self::canvas(1200, 1500, '#7C6A55');
        imagefilledpolygon($im, [90, 70, 1130, 110, 1110, 1450, 70, 1420], self::col($im, '#FBF8F1'));
        $ink = self::col($im, '#26324A');
        $blue = self::col($im, '#2E4FA3');
        self::text($im, strtoupper($company), 600, 200, 60, $blue, 900);
        self::text($im, 'DELIVERY CHALLAN', 600, 300, 40, $ink, 800);
        self::text($im, 'No: ' . $no . '     Date: ' . $date, 600, 380, 32, $ink, 900);
        $y = 480;
        imageline($im, 140, $y - 40, 1060, $y - 30, $ink);
        foreach ($rows as $i => [$name, $qty]) {
            self::text($im, ($i + 1) . '. ' . $name, 450, $y, 30, $ink, 600);
            self::text($im, $qty, 950, $y, 30, $ink, 200);
            $y += 80;
        }
        imageline($im, 140, $y, 1060, $y + 10, $ink);
        self::text($im, 'Received by ____________', 760, 1320, 30, $ink, 600);
        imagefilledellipse($im, 300, 1300, 200, 200, self::col($im, '#C0352B', 85));
        self::save($im, $path, 900);
    }
}
