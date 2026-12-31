# External API: retailers (Egglaand)

Base: `https://v2.happybangladesh.com/api/v1/external`
Header on every call: `X-Api-Key: <EXTERNAL_API_KEY from v2 .env>`
Call it from a server only; never put the key in an app or browser JavaScript.

| Method | Path | Use |
|---|---|---|
| GET | `/retailers` | list (`updated_since`, `after_id`, `limit` up to 1000) |
| GET | `/retailers/{id}` | one shop |
| POST | `/retailers` | add: `name`, `lat`, `lng` required; `owner_name`, `phone`, `address`, `photo` optional |
| POST | `/retailers/{id}` | edit: send only what changes |

Body: JSON, or multipart when sending `photo`.

- `status` = `inactive` means the shop was deleted on v2. Inactive shops cannot be edited.
- Sync: follow `next_after_id` until null, keep the first page's `server_time`, send it as `updated_since` next time.
- Changing `phone` also moves the shop's app login to the new number (PIN/password follow the number).
- Errors: `{"ok": false, "message": "..."}`; 401 bad key, 404 not found, 422 invalid or duplicate (same name at same spot).
