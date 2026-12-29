# Partner API — `/api/v1/partner/*`

See [README.md](README.md) for headers, errors and `X-Op-Id`. Only a **partner** token works here; any other role gets **401**.
Partners sign in with their **web panel password** (the app shows a password field instead of the PIN pad; the shared PIN does not work).

Reads live in `app/Controllers/Api/PartnerApiController.php`. Writes are the web panel's own actions (`app/Controllers/Partner/*`), so validation and messages are the same as on the web.
All writes are online-only and accept `X-Op-Id`.

## Reads

| `GET` | Query | Used by |
|---|---|---|
| `/home` | | Home: badges for the three daily steps + due requests |
| `/trips` | | আউট ফর ডেলিভারি |
| `/trips/planner` | `order_date, delivery_date` | new market: SRs with waiting memos, free delivery men |
| `/trips/{id}` | | loading list |
| `/settlements` | `date` | ভ্যানের হিসাব (also returns `expense_types`) |
| `/day-closing` | `date` | ডে-ক্লোজিং (`open_trips` must be empty before closing) |
| `/orders` | `from, to` (max 31 days; `to` defaults to `from`) | মেমো |
| `/shops/{retailer}/orders` | | a shop's earlier memos |
| `/products`, `/products/{id}/stock` | | স্টক, পণ্য ও দাম / stock book |
| `/lots` | | লট |
| `/damage`, `/expenses` | `date` | ড্যামেজ, খরচ |
| `/bank` | | company balances, payments, unpaid lots |
| `/bank/statement` | `company, from, to` | ledger statement |
| `/ready-sell`, `/ready-sell/shops` | | রেডি সেল |
| `/dues` | | due requests + shops with dues |
| `/delivery-men`, `/delivery-men/{id}/ledger` | `month=YYYY-MM` | attendance, wage, ledger |
| `/settings` | | business info, companies, due rule |

## Writes

| | Body |
|---|---|
| `POST /trips` | `sr_ids[], dsr_id, order_date, delivery_date` |
| `DELETE /trips/{id}` · `DELETE /trips/{id}/srs/{sr}` | pending trips only |
| `POST /trips/{id}/check-all` | tick every product |
| `POST /trips/{id}/items` | `product_id, pcs` (extra goods) |
| `PUT /trips/{id}/items/{product}` | `loaded_pcs` and/or `checked` |
| `DELETE /trips/{id}/items/{product}` | extra goods only |
| `POST /trips/{id}/dispatch` | takes stock (FIFO), notifies DSR + shops |
| `POST /trips/{id}/undo-dispatch` | goods back to their lots, trip `pending` again with the checklist unticked; only while the DSR has recorded nothing on it |
| `POST /settlements/{id}/approve` | `cash_received, returns{product:pcs}` (at most the unsold pcs), `missing_fix` (`dm`/`loss`, required when goods did not come back), `damage_by_company{}, damage_fix` (`dm` default / `loss`), `sr_oc{sr:net}, sr_oc_reason{sr:text}` |
| `POST /settlements/{id}/send-back` | `note` |
| `POST /settlements/{id}/expenses` · `DELETE …/expenses/{expense}` | `type` (a key of `expense_types`), `amount, place`; only while under review |
| `POST /day-closing/close` · `/reopen` | `date`, `fix` (short: `dm`/`loss`, none: `none`), `fix_over` (excess: `baki`/`adv`); a day with both needs both |
| `POST /orders/{id}/cancel` · `/restore` | |
| `POST /products` · `/products/{id}` · `/products/{id}/toggle` | `name, company_id, category_id, unit_type, quantity_per_unit, price_mode, sell_price_unit, mrp, status` |
| `POST /lots` (multipart) | `company_id, source, lot_date, challan_no, vehicle, received_by, challan_photo, items[i][product_id, pcs, invoice_pcs, batch_no, price_pc, expire_date]` |
| `POST /bank` | `company_id, type=payment, amount, method, note, lot_id, date` |
| `POST /ready-sell` | `retailer_id` (or null), `customer_name, paid, items{product:{pcs,rate}}` |
| `POST /ready-sell/shops` | `name, owner, phone, address` |
| `POST /dues/shops/{retailer}/collect` | `amount, method` (cash / bKash / Nagad / `bank`), oldest due first |
| `POST /dues/{id}/approve` · `/due-requests/{id}/approve` · `/reject` | `note` |
| `POST /dues/settings` | `limit, days` |
| `POST /delivery-men` | `name, number, daily_wage, salary, password` |
| `POST /delivery-men/{id}/entries` | `type` (`advance`, `payment`, …), `amount, note, date` |
| `POST /delivery-men/{id}/days` | `date, status` |
| `POST /settings/info` (multipart) | `name, owner_name, phone, trade_license, address, logo` |
| `POST /settings/companies/{id}/toggle` | |

Live updates: the app listens to `partner:{id}` (returned by `GET /auth/channels`) and reloads the open page; `location` events are ignored.
