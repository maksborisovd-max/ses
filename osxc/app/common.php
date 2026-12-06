<?php
declare(strict_types=1);
const CATEGORIES=['Мероприятия','Занятия','Инфраструктура','Спорт'];
define('DATA', getenv('OSC45_DATA') ?: '/var/lib/osc45');
$defaults=json_decode(file_get_contents(__DIR__.'/defaults.json'),true,512,JSON_THROW_ON_ERROR);
function e($s): string {return htmlspecialchars((string)$s, ENT_QUOTES|ENT_SUBSTITUTE,'UTF-8');}
function blank_state(): array {return ['fields'=>[], 'gallery'=>[], 'added'=>[], 'news'=>[]];}
function read_state(): array { $p=DATA.'/content.json'; return is_file($p)? array_replace(blank_state(),json_decode(file_get_contents($p),true,512,JSON_THROW_ON_ERROR)):blank_state(); }
function change_state(callable $fn): void { $lock=fopen(DATA.'/content.lock','c'); if(!$lock || !flock($lock,LOCK_EX))throw new RuntimeException('Не удалось заблокировать хранилище');try{$s=read_state();$fn($s);$tmp=tempnam(DATA,'content-'); if($tmp===false)throw new RuntimeException('Ошибка сохранения');try{if(file_put_contents($tmp,json_encode($s,JSON_PRETTY_PRINT|JSON_UNESCAPED_UNICODE|JSON_THROW_ON_ERROR))===false||!rename($tmp,DATA.'/content.json'))throw new RuntimeException('Ошибка сохранения');}finally{if(is_file($tmp))unlink($tmp);}}finally{flock($lock,LOCK_UN);fclose($lock);} }
function value(string $key): string {global $state,$defaults;return $state['fields'][$key]??$defaults['fields'][$key]['default'];}
function gallery(array $s): array {global $defaults;return array_merge(array_map(fn($p)=>array_replace($p,$s['gallery'][$p['id']]??[]),$defaults['photos']),array_values($s['added']));}
function field(string $key,int $max=10000): string { $v=$_POST[$key]??''; if(!is_string($v)||strlen($v)>$max||!preg_match('//u',$v))throw new RuntimeException('Некорректное поле: '.$key);return trim($v); }
function required_text(string $key,int $max=10000): string {$v=field($key,$max);if($v==='')throw new RuntimeException('Заполните обязательные поля');return $v;}
function category(): string {$v=field('category');if(!in_array($v,CATEGORIES,true))throw new RuntimeException('Неизвестная категория');return $v;}
function upload(): ?string { if(!isset($_FILES['photo'])||$_FILES['photo']['error']===UPLOAD_ERR_NO_FILE)return null; $f=$_FILES['photo']; if($f['error']!==UPLOAD_ERR_OK||$f['size']>10*1024*1024||!is_uploaded_file($f['tmp_name']))throw new RuntimeException('Файл не загружен или больше 10 МБ');$info=@getimagesize($f['tmp_name']);$types=[IMAGETYPE_JPEG=>'jpg',IMAGETYPE_PNG=>'png',IMAGETYPE_WEBP=>'webp']; if(!$info||!isset($types[$info[2]])||$info[0]*$info[1]>30000000)throw new RuntimeException('Допустимы JPG, PNG, WebP до 30 Мп');$name=bin2hex(random_bytes(16)).'.'.$types[$info[2]]; if(!move_uploaded_file($f['tmp_name'],DATA.'/uploads/'.$name))throw new RuntimeException('Ошибка записи фото');chmod(DATA.'/uploads/'.$name,0644);return '/uploads/'.$name; }
function redirect_admin(string $msg=''): never {$_SESSION['flash']=$msg;header('Location: /admin.php',true,303);exit;}
