# parallex_cms

A CLI that generates a real, standalone Rails app. Not a hosted platform, not a
config file you're locked into -- run one command, get an ordinary Rails app in
a folder, `cd` in, run it, deploy it, own it. No dependency on this tool after
that.

A Parallex artifact for the developer community, not just an internal tool.
[MIT](LICENSE) -- use it, change it and sell it, as long as the copyright notice
stays with it.

## Install

From this repo:

```bash
bundle install
```

Run the CLI directly with `ruby -Ilib exe/parallex_cms`, or `bundle exec rake install`
to put `parallex_cms` on your PATH.

## Prefer a page to a command?

```bash
parallex_cms builder
```

Opens a form in your browser: pick a starting point (Online shop, Pages and blog, Appointments,
Just pages), fill in the name and address, press Build. It shows progress and then the steps to
run the site. It makes exactly what the command below makes (same checks, same output). It listens
on your own computer only, refuses requests that name any other host, and needs no extra gems.
`--port` and `--path` change the port and the folder new sites go in (default `~/parallex_sites`).

## Generate a new site

```bash
parallex_cms new my_site --domain mysite.com --host docker --with try-on booking commerce auth --admin-email you@mysite.com
```

`--host` says where the site will run: `render`, `docker` (any host, including a server of your own) or
`other`. Only `render` gets a host file (`render.yaml`); the others get plain steps and the list of settings
the site needs. Leave out `--domain` or `--host` and the tool asks for them. The site itself reads its
settings from environment variables, so nothing in it depends on the host you pick.

`--domain` is required (asked for if left out) -- the real domain this site will be deployed at. Wired
into production's `config.hosts` (Rails' own DNS-rebinding protection) and
`config.action_mailer.default_url_options` in both environments, since every
`_url` helper a generated app uses (mailers, Stripe redirect URLs, canonical
links) needs the real host, not a guess.

`--with` takes every engine you want mounted, space-separated after one flag
(not repeated `--with` flags -- Thor reads it as one array). Leave it off for
a bare Rails app with none of them.

`--admin-email` (only relevant with `--with auth`) seeds the site operator's
account at generation time.

`--palette '#4169ff'` (optional) -- a seed hex color. Writes a real, distinct
`app/assets/stylesheets/palette.css` of derived CSS custom properties
(`--primary`, `--primary-deep`, `--primary-soft`, `--accent`, plus neutrals)
instead of leaving the app unstyled default Rails. Pure Ruby HSL math, no
external gem or API call. Preview one before committing to it:

```bash
parallex_cms palette '#4169ff'
```

```bash
parallex_cms engines   # list what's available
```

This runs a real `rails new`, then for each engine: adds it to the generated
app's Gemfile, `bundle install`s, and runs that engine's own install generator
(copies its migrations, mounts its route). When it's done:

```bash
cd my_site
bin/rails db:migrate
bin/rails server
```

## Which database

`--database sqlite3` (the default), `postgresql` or `mysql`. The site makes no assumption: it uses
whichever one you pick, and the site's own tables are built the same way on all of them.

- **SQLite**: a file in the site's `storage` folder. Nothing to set up. Keep that folder between restarts.
- **PostgreSQL or MySQL**: you give the site one setting, `DATABASE_URL`, a connection string with the
  username and password in it, for example `postgres://USER:PASSWORD@HOST:5432/DATABASE` or
  `mysql2://USER:PASSWORD@HOST:3306/DATABASE`. It is read when the site starts and is never written to a
  file. Set it where your host keeps settings, or in the `.env` file on your own machine.
- **Building the tables**: `bin/rails db:prepare` creates the database if it is missing and builds every
  table the site needs (its own, the job queue, the cache). It is safe to run again. The Render blueprint and
  the Docker image already run it on start. The site's main, cache, queue and cable parts share the one database.
- **Render**: with PostgreSQL, `render.yaml` also creates a Render Postgres database and connects it for you.
  Render has no managed MySQL, so for MySQL set `DATABASE_URL` to your own server.

An existing site can be pointed at another database the same way: add the `pg` or `mysql2` gem, set
`DATABASE_URL`, run `bin/rails db:prepare`.

Checked: the whole engine test suite on SQLite and on PostgreSQL 18, and a generated PostgreSQL site that built
all its tables from a username-and-password connection string. Not yet checked on MySQL.

## Available engines

### try-on (`parallex_cms-try_on`)

Upload a photo, see a product composited onto it -- a wig, glasses, a hat.
Mounts at `/try-on`. Needs `GEMINI_API_KEY` in `.env`
([aistudio.google.com/apikey](https://aistudio.google.com/apikey)).

```ruby
ParallexCms::TryOn::Item.create!(name: "...").photo.attach(io: File.open("..."), filename: "...")
```

### booking (`parallex_cms-booking`)

Mounts at `/booking`. It has two modes, chosen with the `BOOKING_MODE` setting.

**Visit requests (the default).** For a shop whose owner would rather call people back than manage a
calendar. A visitor leaves a name and a phone number or an email, plus optional best times and a note.
There is nothing to click through and no JavaScript is needed. The owner gets an email with the contact
details; the visitor's note is not in the email (it only says a note exists), so private things stay in
the admin. The owner works through the requests at `/booking/admin/visit_requests`, a list that opens on
what is still open, and marks each one New, Called back, Visit booked, Done or Cancelled, with a private
note. The form allows five requests an hour per visitor and has a hidden box that turns scripts away. The
page shows the shop's phone number large enough to tap when one is set (shop settings under commerce, or
`SHOP_PHONE`). The owner's address comes from the shop settings or `SHOP_OWNER_EMAIL`. Older sites:
`bin/rails generate parallex_cms:booking:upgrade` then `bin/rails db:migrate`.

**Time slots (`BOOKING_MODE=slots`).** A single-resource calendar -- one chair, one room, one consultant.
Services with durations, weekly recurring open hours, appointments that can't overlap.

```ruby
svc = ParallexCms::Booking::Service.create!(name: "In-Person Fitting", duration_minutes: 60)
ParallexCms::Booking::AvailabilityRule.create!(day_of_week: 2, start_time: "10:00", end_time: "18:00")
```

### Site identity (pages engine)

`/manage/identity` sets the tagline, the logo and the favicon. The logo and tagline show at the top of every page; the favicon (a square PNG at least 180 pixels wide works best) goes in the browser tab. Name, phone, address and hours are on Business details. Sites made before this: `bin/rails generate parallex_cms:pages:upgrade`, then `bin/rails db:migrate`.

### commerce (`parallex_cms-commerce`)

Products, variants, cart, and Stripe-hosted Checkout. A product's variants carry
up to three choices the shop names itself (Color and Length, or Material and
Size) or none at all -- but every product needs at least one variant row, even a
bare one. Mounts at `/shop`. Needs `STRIPE_SECRET_KEY` and
`STRIPE_WEBHOOK_SECRET` in `.env`.

**Paying with PayPal.** Set `PAYPAL_CLIENT_ID` and `PAYPAL_CLIENT_SECRET` (the keys of a "REST API app" made at
developer.paypal.com) and the cart shows a PayPal button beside the card button. With only the PayPal keys set,
PayPal is the only button. `PAYPAL_MODE=live` takes real money; anything else uses PayPal's test sandbox, so
try it there first. The buyer approves the payment on PayPal's page and comes back to the shop, which takes the
money and makes the order. A PayPal order looks like a card order everywhere (order screen, receipt, owner
email, stock, discount codes) and says which was used. Items ordered from a supplier hold the money instead of
taking it, and the owner charges it with Confirm, as with a card; PayPal keeps such a hold for 29 days but only
promises the funds for the first 3, so confirm early. Refunds and cancelling a hold work the same way. Optional:
add a webhook in the PayPal app pointing at `/shop/webhooks/paypal` for "Payment authorization voided" and set
`PAYPAL_WEBHOOK_ID` to its id, so a hold PayPal let lapse shows as cancelled. Amounts are in US dollars. Shops
installed earlier run `bin/rails generate parallex_cms:commerce:upgrade` then `bin/rails db:migrate`.

**Colors, materials and the color map.** For shops where what you can pick depends on where it comes from (a filament
material, a wig maker, a supplier). All of it is set up from the admin screens, with no code:

1. *Colors* holds the shop's colors: a name, a shade, an optional group (Woods) and whether it is in use.
2. *Color map* has the colors down the side and the places they come from across the top (PLA, PETG, Gabor). Each box is
   *In stock*, *Special order* or *Not offered*, and can carry the shade that color really is from that source. A blue
   from one maker is not the blue from another, so the shade is per box.
3. On a product, write a choice list as `Color: @palette` (every color), `@palette:Woods` (one group), `@palette/PETG`
   (only what comes in PETG) or `@palette:Woods/PLA`. A color with nothing set in a source is left out of that source's lists.
4. A product can also list the *materials* it comes in, one per line as `Name: note`. One material means no choice (it is
   recorded on the order). Several means the buyer picks one, and the colors offered narrow to that choice. What the
   first choice is called ("Material", "Maker") is set on the Settings screen.
5. *Materials that join* (on the Color map screen) lists the pairs that can be joined in one piece, such as Wood with PLA.
   A material joins only with itself unless you list a pair. On a piece with more than one color, the buyer picks the
   material for the first part. Later parts (a trim, a top) then offer the colors of that material and of any material
   that joins with it, if the product offers that material too. The pair works both ways.
6. A special-order material or color does not go to the cart. It opens a quote request with the item, material and colors
   filled in; the quote needs the buyer's name, email and phone (the phone can be made optional in Settings), and the price
   and lead time are settled in a conversation.

Many colors? *Colors > Load colors and the map from a spreadsheet* takes a CSV with one row per color: `color`, `hex`, `group`,
then one column per material, maker or supplier whose boxes say `stock`, `special` or nothing (add a shade as `stock #1f3a93`).
*Take out what the shop has now* writes the same sheet, so the whole map can be edited in a spreadsheet and loaded back. You see
what will change before anything is saved. A column in the sheet is made to match it; colors and columns not in the sheet are
left alone, and nothing is deleted.

What a buyer can add to an item is set with `personalization`: `none`, `text`
(a box they type in, labelled with `personalization_prompt`, such as "Name for
the coaster"), `choices` (they pick one value from each list the shop sets up,
such as `Base color: Tan | Brown` and `Trim color: White | Cream`, up to four
lists) or `both` (the lists and the typed box, such as colors and a name on one coaster). What they picked is saved on the cart line and the order line, and shows
in the cart, the order screen and the owner's email.

How a product reaches the buyer is one of three, set with `supply`:
`stocked` (kept on the shelf and counted), `supplier` (ordered from a named
supplier when it sells; the card is held until you confirm) or `made_to_order`
(made when it sells, so no stock limit). `lead_days_min` and `lead_days_max`
give the time as a range of days, shown on the product page and in the cart
("Ships in 3 to 5 days", "Ready in 3 to 5 days"). Both are optional.

```ruby
p = ParallexCms::Commerce::Product.create!(name: "...", base_price_cents: 9900,
                                          supply: "made_to_order", lead_days_min: 3, lead_days_max: 5,
                                          personalization: "choices",
                                          personalization_choices_text: "Base color: Tan | Brown\nTrim color: White | Cream")
p.variants.create!(options: { "Color" => "Black", "Length" => "18 in" }, stock_quantity: 5)
```

A spreadsheet saved as CSV loads the whole catalog; the sample sheet in the admin
shows every column. Older sheets that say `order_type` and `made_here` still load.

No card data ever reaches the generated app -- checkout redirects to Stripe's
own page, and orders are created from the `checkout.session.completed`
webhook.

Until the owner sets up shipping zones or tax rates, checkout asks Stripe for a shipping address and
saves it on the order (`order.ship_to_lines` gives it as lines for a label or an email). Only United
States addresses are accepted unless a shop says otherwise, in an initializer:
`ParallexCms::Commerce.shipping_countries = %w[US CA]`.

**Shipping, tax and discount codes.** Once the owner adds a shipping zone (under Shipping in the admin) or a
tax rate, the cart asks for the address first and shows the whole price before the buyer pays:
items, discount, shipping, tax, total. `Pricing` is the one place those numbers are worked out; the cart
page, the Stripe session and the saved order all use it, and the order keeps exactly what the buyer was
shown. A zone covers countries, or only some states of them, and has rates (a price, free over some order
amount, limited to a weight or order-size range). A state tax rate beats a country one, and a product can
be marked not taxable. A discount code is a percent or a dollar amount off, optionally with free shipping,
a smallest order, dates and a use limit; Stripe is given the discount as a one-time coupon because it
cannot take a negative line. Downloads and link-out products add no shipping. Prices are only as right as
what the owner enters; tax rates are not looked up for you.

**Box sizes and Pirate Ship.** Save each box you ship in once (name, length, width, height, packed
weight), pick it on a product, and the size follows into each order line. **Ship with Pirate Ship** in
the admin downloads a spreadsheet of paid orders to import into Pirate Ship (name, address, weight, box
size, contents), and takes tracking back from a Pirate Ship file or from pasted lines (`order number,
tracking number`). It shows what it will do first, then marks the orders shipped and can email each
customer a tracking link. Pirate Ship's own export format is not confirmed, so the importer finds its
columns by heading (Order ID, Tracking Number, Carrier) and the pasted-lines route always works.

**Refunds.** The order page refunds part or all of a payment through Stripe or PayPal (whichever took it), records it, and can put
the items back in stock for a full refund. Nothing is recorded unless the service accepts the refund.

**Product types.** A product is something shipped, a **download** (a file the buyer reaches through a
signed link that lasts 30 days, shown after paying), or **sold elsewhere** (the page links out and there is
no cart). Categories can sit inside one group ("Wigs > Short wigs"), products can carry tags, and
shoppers can leave reviews that show only after the owner approves them (with a "bought it here" mark
when the email matches an order, and star ratings in the page's structured data).

**Search and sharing for products.** Each product has an optional search title, search description and
photo text (under "How it looks in search results" on the product form). Left blank, the page builds them:
"Name by Brand | Shop name", the start of the description (or the name, brand and price), and the product
name for photos. The product page fills the layout's title, description and share-picture slots and writes
Product data for search engines: brand, one price or a price range in dollars, in stock or out of stock,
a code when there is only one variant, and star ratings when there are approved reviews. A shop installed
earlier runs the commerce upgrade generator and `db:migrate`.

The owner sees orders at `/shop/admin/orders` (behind the auth engine's login, like the product
screens): a list that opens on what still needs doing, and a page for each order with what to make,
where to send it, and buttons for **Start production**, **Mark shipped** (with an optional carrier and
tracking number) and **Cancel**. Cancelling only changes the order here; it does not refund the
customer or put stock back, so use Refund on the order page to give money back. Customers get a shipped email when you ask for one.

For custom and bulk jobs there is a **Request a quote** page at `/shop/quote`: the buyer gives their
name, email, what they want made, how many, how many colors, and a date if they have one. Nothing is
charged. A hidden box and a limit of five requests an hour per visitor turn away scripts. The owner reads
the requests at `/shop/admin/quote_requests`, replies by email with a price, and marks each one New,
Quoted, Won or Lost, with the price quoted and a private note.

**Email to the owner.** When a quote request comes in, and when an order is paid, the shop emails the
owner. For a quote request, replying to that email answers the buyer. Where it goes is a setting the
owner changes at `/shop/admin/settings`, per shop (blank means no emails), and the page has a button
that sends a test email. The same page holds the shop's name, which starts every email subject, so one
person who owns several shops can tell them apart. Until the owner saves them, a shop uses
`SHOP_OWNER_EMAIL` and `SHOP_NAME` if those are set. No address or name is built in. Passwords and tokens
are not settings on that page: they stay in the host's environment. Customers are not emailed yet.

Sending needs a mail service, set up with environment variables where the site is hosted (they are
never kept in the code):

- Postmark: `POSTMARK_SERVER_TOKEN` (the Server API token) and `MAIL_FROM`, an address or domain
  Postmark has verified. The token is used as both user name and password, so no gem is needed.
- Any other service: `SMTP_ADDRESS`, `SMTP_PORT` (587 if not set), `SMTP_USERNAME`, `SMTP_PASSWORD`
  and `MAIL_FROM`. If both are set, `SMTP_ADDRESS` wins.
- Gmail or Google Workspace, fine for a shop with few orders: `SMTP_ADDRESS=smtp.gmail.com`,
  `SMTP_PORT=587`, `SMTP_USERNAME` the full address, and `SMTP_PASSWORD` an app password (Google
  Account, Security, 2-Step Verification, App passwords), not the sign-in password. `MAIL_FROM` can be
  left out; the user name is used. Mail then goes out as that mailbox and shows in its Sent folder.
  Google limits how many a day (a few hundred for a free account, as far as we know), and a Workspace
  administrator can turn app passwords off. Not tested against Google's servers yet.

A mail problem never loses anything: the quote request or order is saved first, and a failure to send is
only written to the log. Because this is set up inside the commerce engine, it also lets the auth engine's
reset-password email send on any shop that has commerce.

A shop installed with an older version runs
`bin/rails generate parallex_cms:commerce:upgrade` and then `bin/rails db:migrate`
to get what was added since (the shipping address, shipping and tracking details, quote requests,
the settings table, "made to order", "show on the try-on page", and the shipping, tax, coupon, box size,
refund, review and category tables). It is safe to run more than once. Until a shop does,
paid orders still save, just without the address; the address stays visible in
the Stripe dashboard.

#### JSON API for orders and shipping tools

For another service (a shipping tool, an accounting sync) the shop has a small JSON API under
`/shop/api/v1`. The super admin makes a key at `/shop/admin/api_keys`: give it a name, and choose whether it
may also post tracking numbers. The key is shown once; only a fingerprint is stored, and a key can be
stopped at any time. Every request sends `Authorization: Bearer pcms_...`. Responses are JSON, money is in
cents, weight in ounces, size in inches. Over 120 requests a minute from one address answers 429.

- `GET /shop/api/v1/orders?status=ready|shipped|all&limit=50&after_id=0` lists orders, oldest first.
  `ready` (the default) is paid or in-production orders that have a shipping address. When a page is full,
  `next_after_id` is the value to send as `after_id` for the next page.
- `GET /shop/api/v1/orders/:id` shows one order: customer, ship-to address, items, package weight and box
  size (null where the lines disagree), totals, shipped time and tracking.
- `POST /shop/api/v1/orders/:id/tracking` with `tracking_number`, `carrier` and optionally `notify=true`
  marks the order shipped and, with `notify`, emails the customer. Needs a key that may write. An order that
  is already shipped, cancelled or unpaid answers 422 with the reason.

Upgrade an older shop with `bin/rails generate parallex_cms:commerce:upgrade` and `bin/rails db:migrate`.

#### Return rules

Under Catalog, **Return rules**. A rule is a named set of terms:

- returns accepted or not; if accepted, how many days after delivery, the condition in your words ("in unused condition"), and who pays return shipping
- how many days a buyer has to report a defect, whether you replace, refund or either, and who pays that shipping
- optional wording of your own, short (product page, cart, receipt) and long (the Returns page); leave them blank and the screen writes the sentence from the numbers

Mark one rule as the shop's default. On a product, **Returns** picks a different rule. A shop with one policy needs one rule ("Final sale"); a shop that mixes custom and stock items needs two. Each order line keeps the wording the buyer was shown, so changing a rule later never rewrites an earlier sale. A shop with no rules says nothing about returns.

### auth (`parallex_cms-auth`)

The *site's own operator* signing in -- the shop owner, for
example -- not public registration. There is no signup form; `parallex_cms new
--admin-email you@mysite.com` seeds the one account, with a random throwaway
password nobody needs to know, since the real first sign-in is via "forgot
password" (a genuine emailed reset link). Mounts at `/admin`. The reset email
needs a mail service: see "Email to the owner" under commerce for the environment variables
(`POSTMARK_SERVER_TOKEN` or `SMTP_*`, and `MAIL_FROM`). That setup lives in the commerce engine, so
for now a shop that has auth but not commerce cannot send the reset email.

To gate any other view (in the host app, or another engine) behind this
login: `include ParallexCms::Auth::Authentication` in that controller.

**Roles.** Each account is a *super admin*, an *admin* or an *editor*. The account made at install is a
super admin, and so is every account that existed before roles were added.

- **Super admin** controls everything: the design (pages and blog), shop settings, shipping, sales tax, and
  who has an account.
- **Admin** has catalog and customer-support controls: products, photos, imports and box sizes; orders,
  shipping labels, refunds, discount codes, reviews, quote requests, phone orders and abandoned carts. An admin
  cannot shape the design, change shop settings, shipping or tax rules, or see the team list.
- **Editor** can open pages and the blog and nothing else.

Anything a role may not open answers with a plain "not open to your account" page, and the menu only shows
links the person can use. A new shop screen is closed to everyone but the super admin until it is given an
area. The super admin keeps the list at `/admin/team` (also in the shop's menu): add a person by email and
pick a role, and they get an email with a link, good for seven days, to choose their own password. The
super admin can change a role, send the invitation again, or remove someone. There is always at least one
super admin, and you cannot remove your own account. To restrict a controller of your own to one area:
`restrict_to :pages` (or `:posts`, `:catalog`, `:support`, `:team`) after including `Authentication`.

A site installed before roles existed: `bin/rails generate parallex_cms:auth:upgrade`, then `bin/rails db:migrate`.

```ruby
ParallexCms::Auth::User.create!(email_address: "...", password: SecureRandom.hex(20))
```

### posts (`parallex_cms-posts`)

A blog with editing screens, so the site's owner can publish without a developer.
Public list at `/blog`, one page per post at `/blog/<slug>`, an Atom feed at
`/blog/feed`. Editing is at `/blog/admin/posts`, behind the auth engine's
login: write in a simple editor (headings, bold, italic, links, lists), add an optional
cover image, save as a draft, then Publish or Unpublish. A draft is never visible to
the public. Bodies are stored as HTML and sanitized when shown.

Install it with `--with auth posts`. Without the auth engine the editing
screens refuse to open at all (404) instead of opening to everyone. Uses Active
Storage for the cover image (the install generator sets it up if missing). The
editor is Trix, loaded from unpkg.

```ruby
ParallexCms::Posts::Post.create!(title: "...", body: "<p>...</p>").publish!
```

**Import.** `/blog/admin/wordpress_import` reads a WordPress export file (WXR) and brings
in posts and pages. Running it twice does not duplicate anything.

**Ideas, first drafts and reminders.** Owners who do not post often get help:

- `/blog/admin/ideas` is an inbox. Jot down a thing to write about; it waits there.
- Optional AI first drafts. Set `ANTHROPIC_API_KEY` in the site's environment (never in the
  database or the repo; `POSTS_AI_MODEL` changes the model). Then "Write a first draft for me"
  and "Give me some ideas" appear. A draft is always saved as a **draft**, flagged
  "a computer wrote this", cleaned to a few safe tags, and never published for anyone. The
  prompt tells the model not to invent facts and to leave `[brackets]` for details only the
  owner knows. Requests are capped at 20 a day. What is sent: the idea, its notes, the
  owner's "how I sound" text, and the titles of recent posts. Without a key the feature is
  simply hidden.
- Reminders: when no post has gone out for N days (default 14, set at `/blog/admin/settings`,
  0 turns them off), people who can write posts get one gentle email per period, and the
  posts screen shows a line at the top. The email goes through a daily Solid Queue job
  (`config/recurring.yml`; set `SOLID_QUEUE_IN_PUMA=true` or run `bin/jobs`). Generated
  `render.yaml` files set it for you.

Existing sites: `bin/rails generate parallex_cms:posts:upgrade && bin/rails db:migrate`.

## How an engine is built, if you're adding one

Each engine in `engines/` is a real Rails Engine gem:

- `isolate_namespace Namespace::Here` in `lib/.../engine.rb`, so its routes,
  models, and `table_name_prefix`d tables can never collide with the host
  app's own.
- `layout "application"` set explicitly in its `ApplicationController` --
  isolated engines do *not* automatically inherit the host app's layout, so
  without this every view renders as a bare HTML fragment with no `<head>`,
  no CSRF meta tag, and any POST from the engine's own JS fails.
- An install generator (`lib/generators/.../install_generator.rb`) that
  copies migrations and mounts the engine's route -- this is what
  `AppGenerator` runs automatically, and what you can also run by hand
  against any existing Rails app.
- Registered in `ParallexCms::ENGINES` (`lib/parallex_cms.rb`) so `--with`
  and `parallex_cms engines` both pick it up.

Test it for real, not just by reading the code: `parallex_cms new test_app --with your-engine`,
migrate, seed something, run the server, click through it in a browser.

### pages (`parallex_cms-pages`)

Static pages (About, Contact, Returns), a home page, a menu, and a coming-soon switch. Pages are
written at `/manage/pages` behind the auth engine's login. One published page is the home page. Pages
marked "show in menu" appear where the layout calls `parallex_pages_menu` (the generated layout does).

A page can sit under one other page, two levels deep: About, then About/Team at `/about/team`. Pick the
parent on the page's form. A sub-page is public only while its parent is published, the parent's menu
entry lists its menu sub-pages, and a page with sub-pages cannot be deleted until they are moved or
deleted. A site installed before this release runs `bin/rails generate parallex_cms:pages:upgrade`, then
`bin/rails db:migrate`.

Search and sharing: each page has its own title and description for search results (blank uses the page
title and the start of the text), a picture for when it is shared, a width (standard, narrow or wide) and
a switch to hide the title. `/sitemap.xml` lists every public page, plus the blog's posts and the shop's
products when those features are installed, and `/robots.txt` points search engines at it and keeps them
out of the owner's screens. When a published page's address changes, an automatic 301 redirect is made for
it and for its sub-pages (anyone, search engines included, who asks for the old address is sent to the new
one). Add your own at `/manage/redirects`. A live page always beats a redirect at the same address.

Pictures live at `/manage/media` (JPEG, PNG, GIF or WebP up to 10 MB; SVG is refused because it can carry
script). Each has a name and the words a screen reader says. On a page's form, click a picture to put it
in the text. The pictures are kept by Active Storage, which the installer sets up. A site installed before
these features runs `bin/rails generate parallex_cms:pages:upgrade`, then `bin/rails db:migrate`.

Business details are at `/manage/business`: name, kind of business (store, health and beauty and so on),
phone, street address, area served, hours for each day and a free line such as "Fittings by appointment".
A day with only one time is refused. When filled in, every page shows a large tap-to-call number at the top
and a footer with the address, hours and area, and the page tells search engines it is a local business
with its address, phone and opening hours (new sites use this in place of the plain organization data). Until the owner
fills in a name or phone, a shop with commerce uses its shop name and phone. A site installed before this
runs `bin/rails generate parallex_cms:pages:upgrade`, then `bin/rails db:migrate`; that adds the header and
footer to the layout, but an older layout keeps its plain organization data.

Coming soon is at `/manage/settings`. While it is on, visitors get the announcement (HTTP 503, so
search engines know it is temporary). The owner's screens, health checks, files and the Stripe webhook
stay open. A private link (`/?preview=<token>`) sets a cookie so the owner, or anyone the owner trusts,
sees the real site. Make a new link at any time and the old one stops working.

To start a new site hidden, build it with `--coming-soon` (needs `--with auth pages`). The first
`bin/rails db:prepare` (or `db:seed`) switches the announcement on. Open `/manage/settings` for the
private preview link. The switch is set only when the database is first made, so a later deploy never
turns it back on after the owner turned it off.

Install it with `--with auth pages`. Pages is mounted last so every other feature's address wins.
