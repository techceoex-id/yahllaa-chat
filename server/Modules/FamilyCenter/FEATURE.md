# Families

Users create or join families, grow them through the gifts their members receive, and compete on daily, weekly and monthly rankings. The panel sets the creation price and the family levels (experience, member capacity and admin capacity).

## Tables

- `families`: family record, owner, name, introduction, notice, picture, experience and current level.
- `family_members`: membership and role (1 owner, 2 admin, 3 member). One user belongs to at most one family.
- `family_join_requests`: pending, accepted and rejected join requests.
- `family_levels`: level name, pictures, required experience, maximum members and admins.
- `family_reports`: one report per user per family with reason and optional details.

## API

All routes are under `/api/families` and require `auth:sanctum`.

- `GET /config`
- `GET /list?q=`
- `GET /ranking?period=day|week|month`
- `GET /{id}`
- `POST /create`
- `POST /{id}/update`
- `POST /{id}/delete`
- `POST /{id}/join`
- `GET /{id}/requests`
- `POST /requests/{requestId}/accept`
- `POST /requests/{requestId}/reject`
- `POST /{id}/leave`
- `POST /{id}/members/{userId}/remove`
- `POST /{id}/members/{userId}/role`
- `POST /{id}/report`

## Panel

Section **Families** with Families, Family Levels, Family Users, Family Reports and Family Settings.

## Gift growth

When the Gifts feature dispatches `GiftSent`, each receiver's family receives experience equal to the gift value. The family level is recalculated and members are notified on level up.
