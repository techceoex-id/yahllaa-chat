#!/bin/sh
php artisan tinker --execute='
foreach ([1,21] as $id) {
  $u = \DB::table("users")->where("id",$id)->first(["id","name","uid","email","phone","created_at"]);
  if (! $u) { echo "USER=".$id." tidak ada\n"; continue; }
  echo "USER=".$id." name=".$u->name." uid=".$u->uid." email=[".($u->email ?? "")."] phone=[".($u->phone ?? "")."]\n";
}
echo "EMAIL_TERISI=".\DB::table("users")->whereNotNull("email")->where("email","!=","")->count()."\n";
' 2>&1 | grep -E "^USER=|^EMAIL_TERISI=" | cut -c1-260
