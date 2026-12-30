<?php
// SRC BODIES CASES OUT: spatie/robots-txt.
error_reporting(E_ALL);
set_error_handler(function ($no, $text) { throw new ErrorException($text); });
[, $src, $bodies_file, $cases_file, $out_file] = $argv;
spl_autoload_register(function ($c) use ($src) { require $src . '/' . str_replace(['Spatie\\Robots\\', '\\'], ['', '/'], $c) . '.php'; });
$bodies = [];
foreach (file($bodies_file, FILE_IGNORE_NEW_LINES) as $l) { [$k, $b] = explode("\t", $l); $bodies['k' . $k] = base64_decode($b, true); }
$out = fopen($out_file, 'w');
$last = null; $r = null;
foreach (file($cases_file, FILE_IGNORE_NEW_LINES) as $l) {
  [$k, $b, $u, $token] = explode("\t", $l);
  try {
    if ($b !== $last) { $last = $b; $r = null; $r = new Spatie\Robots\RobotsTxt($bodies['k' . $b]); }
    if ($r === null) throw new RuntimeException('refused');
    $got = $r->allows(base64_decode($u, true), $token);
    $answer = $got === true ? '1' : ($got === false ? '0' : 'E:value');
  } catch (Throwable $e) { $answer = 'E:' . get_class($e); }
  fwrite($out, "$k\t$answer\n");
}
fclose($out);
