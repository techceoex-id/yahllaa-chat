<?php
$u = App\Models\User::find(1);
$paths = ['/api/profile/get/1', '/api/profile/get/21'];
foreach ($paths as $p) {
    $req = Illuminate\Http\Request::create($p, 'GET');
    $req->headers->set('Accept', 'application/json');
    $req->setUserResolver(fn () => $u);
    $res = app()->handle($req);
    $d = json_decode($res->getContent(), true);
    $data = $d['data'] ?? $d;
    if (isset($data['user'])) { $data = $data['user']; }
    echo "PATH=".$p." STATUS=".$res->getStatusCode()."\n";
    foreach (['colored_name','color_name','has_color_name','ncolor','frame','vip'] as $k) {
        $v = array_key_exists($k, $data) ? $data[$k] : 'TIDAK ADA';
        echo "  ".$k.'='.(is_array($v) ? json_encode($v) : (string) $v)."\n";
    }
    echo "  KEYS=".implode(',', array_slice(array_keys($data), 0, 40))."\n";
}
