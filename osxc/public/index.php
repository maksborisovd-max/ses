<?php
require __DIR__.'/../app/common.php';
$state=read_state();$photos=gallery($state);
header('Content-Type: text/html; charset=utf-8');
require __DIR__.'/../app/template.php';
