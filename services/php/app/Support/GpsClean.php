<?php

declare(strict_types=1);

namespace App\Support;

/**
 * Cleans a day of raw phone GPS points for drawing. Raw rows stay untouched in the database;
 * this runs on read, so the rules can change and old days are drawn with them too.
 *
 * Points are [t, lat, lng, accuracy_m|null], sorted by t.
 */
final class GpsClean
{
    private const MAX_ACC_M = 50;      // weaker fixes are dropped
    private const NULL_ACC_M = 20;     // accuracy assumed when the phone sent none
    private const MAX_SPEED = 22.0;    // m/s ≈ 80 km/h, a van in town
    private const SPIKE_M = 100;       // out-and-back jump size that counts as a spike
    private const RESET_AFTER = 3;     // this many agreeing "too fast" points mean the van really moved
    private const STILL_M = 25;        // standing within this radius is one place
    private const KALMAN_Q = 3.0;      // m/s of expected movement noise
    private const SIMPLIFY_M = 4.0;    // drawing tolerance

    /**
     * @param list<array{0:int,1:float,2:float,3:?int}> $raw
     * @return array{points: list<array{0:int,1:float,2:float}>, full: list<array{0:int,1:float,2:float}>}
     *         full = cleaned points for stops and distance, points = the same, thinned for drawing
     */
    public static function run(array $raw): array
    {
        $p = array_values(array_filter($raw, static fn(array $x): bool => $x[3] === null || $x[3] <= self::MAX_ACC_M));
        $p = self::dropSpikes($p);
        $p = self::speedGate($p);
        $p = self::kalman($p);
        $p = self::clampStill($p);
        $full = array_map(static fn(array $x): array => [$x[0], round($x[1], 6), round($x[2], 6)], $p);

        return ['points' => self::simplify($full), 'full' => $full];
    }

    public static function meters(array $a, array $b): float
    {
        $y = ($b[1] - $a[1]) * 111320;
        $x = ($b[2] - $a[2]) * 111320 * cos(deg2rad($a[1]));

        return sqrt($x * $x + $y * $y);
    }

    private static function acc(array $x): float
    {
        return (float) ($x[3] ?? self::NULL_ACC_M);
    }

    /** A → B → C where B is far from both and A, C are close together: B is a jump. */
    private static function dropSpikes(array $p): array
    {
        $n = count($p);
        if ($n < 3) {
            return $p;
        }
        $out = [$p[0]];
        for ($i = 1; $i < $n - 1; $i++) {
            $a = $out[count($out) - 1];
            $b = $p[$i];
            $c = $p[$i + 1];
            $ab = self::meters($a, $b);
            $bc = self::meters($b, $c);
            if ($ab > self::SPIKE_M && $bc > self::SPIKE_M && self::meters($a, $c) < 0.5 * min($ab, $bc)) {
                continue;
            }
            $out[] = $b;
        }
        $out[] = $p[$n - 1];
        // the very first point can be the jump too
        if (count($out) >= 3 && self::meters($out[0], $out[1]) > self::SPIKE_M && self::meters($out[0], $out[2]) > self::SPIKE_M
            && self::meters($out[1], $out[2]) < 0.5 * self::meters($out[0], $out[1])) {
            array_shift($out);
        }

        return $out;
    }

    /** Faster than a van can go (allowing for both fixes' error) is a wrong fix, unless several in a row agree. */
    private static function speedGate(array $p): array
    {
        $out = [];
        $held = [];
        foreach ($p as $x) {
            if ($out === []) {
                $out[] = $x;
                continue;
            }
            $prev = $out[count($out) - 1];
            $d = max(0.0, self::meters($prev, $x) - (self::acc($prev) + self::acc($x)) / 2);
            if ($d / max(1, $x[0] - $prev[0]) <= self::MAX_SPEED) {
                $out[] = $x;
                $held = [];
                continue;
            }
            // too fast: keep it aside; if the next ones agree with each other, the van really is there
            $last = $held[count($held) - 1] ?? null;
            if ($last !== null && self::meters($last, $x) / max(1, $x[0] - $last[0]) > self::MAX_SPEED) {
                $held = [];
            }
            $held[] = $x;
            if (count($held) >= self::RESET_AFTER) {
                array_push($out, ...$held);
                $held = [];
            }
        }

        return $out;
    }

    /** Smooths small GPS wobble; fixes with a bigger error move the line less. */
    private static function kalman(array $p): array
    {
        $var = -1.0;
        $lat = $lng = 0.0;
        $t = 0;
        foreach ($p as $i => $x) {
            $acc2 = self::acc($x) ** 2;
            if ($var < 0 || $x[0] - $t > 600) { // first point, or after a long gap: start fresh
                [$lat, $lng, $var] = [$x[1], $x[2], $acc2];
            } else {
                $var += max(1, $x[0] - $t) * self::KALMAN_Q ** 2;
                $k = $var / ($var + $acc2);
                $lat += $k * ($x[1] - $lat);
                $lng += $k * ($x[2] - $lng);
                $var *= 1 - $k;
            }
            $t = $x[0];
            $p[$i] = [$x[0], $lat, $lng, $x[3]];
        }

        return $p;
    }

    /** Standing still: every point of the stay becomes the stay's centre, so the line does not zigzag. */
    private static function clampStill(array $p): array
    {
        $out = [];
        $n = count($p);
        for ($i = 0; $i < $n; $i = $j) {
            $sumLat = $p[$i][1];
            $sumLng = $p[$i][2];
            $j = $i + 1;
            while ($j < $n) {
                $k = $j - $i;
                $c = [0, $sumLat / $k, $sumLng / $k];
                if (self::meters($c, $p[$j]) > self::STILL_M) {
                    break;
                }
                $sumLat += $p[$j][1];
                $sumLng += $p[$j][2];
                $j++;
            }
            $k = $j - $i;
            if ($k < 3) {
                for ($m = $i; $m < $j; $m++) {
                    $out[] = $p[$m];
                }
                continue;
            }
            $lat = $sumLat / $k;
            $lng = $sumLng / $k;
            $out[] = [$p[$i][0], $lat, $lng, null];
            $out[] = [$p[$j - 1][0], $lat, $lng, null];
        }

        return $out;
    }

    /** Douglas–Peucker, keeping the first and last point. */
    private static function simplify(array $p): array
    {
        $n = count($p);
        if ($n < 3) {
            return $p;
        }
        $keep = array_fill(0, $n, false);
        $keep[0] = $keep[$n - 1] = true;
        $stack = [[0, $n - 1]];
        while ($stack !== []) {
            [$a, $b] = array_pop($stack);
            $max = 0.0;
            $idx = -1;
            for ($i = $a + 1; $i < $b; $i++) {
                $d = self::offLine($p[$i], $p[$a], $p[$b]);
                if ($d > $max) {
                    [$max, $idx] = [$d, $i];
                }
            }
            if ($idx >= 0 && $max > self::SIMPLIFY_M) {
                $keep[$idx] = true;
                $stack[] = [$a, $idx];
                $stack[] = [$idx, $b];
            }
        }

        return array_values(array_filter($p, static fn(int $i): bool => $keep[$i], ARRAY_FILTER_USE_KEY));
    }

    /** Distance in metres from point x to the segment a–b. */
    private static function offLine(array $x, array $a, array $b): float
    {
        $k = 111320 * cos(deg2rad($a[1]));
        [$ax, $ay, $bx, $by, $px, $py] = [$a[2] * $k, $a[1] * 111320, $b[2] * $k, $b[1] * 111320, $x[2] * $k, $x[1] * 111320];
        $dx = $bx - $ax;
        $dy = $by - $ay;
        $len = $dx * $dx + $dy * $dy;
        $t = $len > 0 ? max(0, min(1, (($px - $ax) * $dx + ($py - $ay) * $dy) / $len)) : 0;

        return hypot($px - ($ax + $t * $dx), $py - ($ay + $t * $dy));
    }
}
