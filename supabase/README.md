# FORMA — Supabase setup

This repository contains the FORMA storefront. The shared catalogue, accounts and orders are being moved from browser-only localStorage to Supabase.

## 1. Create a Supabase project

Create a project at https://supabase.com/dashboard. Keep the database password private.

## 2. Create the database schema

Open **SQL Editor** in the Supabase dashboard, create a query, paste the complete contents of [schema.sql](./schema.sql), and run it.

## 3. Get the browser connection values

In **Project Settings → API**, copy:
- Project URL
- Publishable key (or legacy anon/public key)

These two values are intended for browser use when Row Level Security is enabled. Never put a service_role or secret key in this repository or in frontend code.

## 4. Seller access

New accounts are customers by default. After registering the account that should manage the shop, an administrator must change that account's role to `seller` in the Supabase SQL Editor. Find the account UUID in **Authentication → Users**, then run:

```sql
update public.profiles
set role = 'seller'
where id = 'PASTE-ACCOUNT-UUID-HERE';
```

Do not make a visitor a seller unless you intend to grant product-management access.

## Important

- GitHub stores the source code; Supabase stores shared live data.
- The schema does not process real payments.
- Do not publish private keys, database passwords, or service_role keys.
