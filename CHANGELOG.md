# Changelog

## Unreleased

- Shipping: a shop with things to ship and no shipping zone no longer ships free by accident. Admin shows a warning, checkout holds ("shipping is not set up"), and the owner can say "we ship everything free" on the Shipping screen. A shop that already has products when it upgrades keeps working as before. Upgrade: `parallex_cms:commerce:upgrade`, then `db:migrate`.
- Site identity: a switch, "Show the business name next to the logo", for a logo with no words in it. Off by default. Upgrade: `parallex_cms:pages:upgrade`, then `db:migrate`.
- Site header: a site with a business name but no logo and no tagline now shows its name at the top, linked home.
- Materials that join: an owner setting on the Color map screen lists which materials can be joined in one piece (Wood with PLA). Later color parts of a piece then offer the colors of every material that joins with the chosen one. Run the upgrade generator, then db:migrate.
- Menu links: a page in the menu can be a link to another part of the site (/shop) or an https:// address (`link_url`). Links stay out of the sitemap.
- Shop wording settings: the quote line, the options dropdown label and days-or-weeks lead times are now owner settings. The dropdown is hidden when a product has one unnamed option. Shops that upgrade keep their old quote line. Run the upgrade generator, then db:migrate.
- **pages: site identity.** `/manage/identity`: a tagline, a logo and a favicon, uploaded from the screen. The logo and tagline show at the top of every page, the favicon and touch icon go in the head, and the logo is the sharing picture on pages without their own. The name search engines see comes from Business details. Existing sites: run the pages upgrade, then `db:migrate`.
- **pages: fix for broken pictures.** The page catch-all answered Rails' own `/rails/active_storage/...` addresses "not found", so no uploaded picture loaded on a site with pages. It now leaves `/rails/` alone.
- **commerce: photo links in the catalog sheet.** A `photo_urls` column (https links, up to 6, separated by spaces or `|`) loads a product's pictures when it is first made. Only https, never a private address, picture types only, 10 MB each. A picture that does not load is reported and the product is still made.
- **new sites get a design.** The generator writes `parallex_base.css`, which styles header, menu, shop grid, forms and footer from the palette's colors, and `application.css` now loads the palette (it was generated but never linked).
- **commerce: return rules.** Name your own terms once ("Custom: final sale, defects replaced within 7 days", "Off the shelf: 30 days, in unused condition, buyer pays return shipping"), mark one as the shop's default and pick another on any product. Buyers read the terms on the product page, in the cart and on a Returns page; each order line keeps the wording the buyer saw, and the receipt prints it. Write the sentence yourself or let the screen write it from the numbers. Run the commerce upgrade and `db:migrate`.
- **Choose the database.** `--database sqlite3|postgresql|mysql` (also a choice in the page builder). For PostgreSQL and MySQL the site reads one setting, `DATABASE_URL` (username and password inside it, never written to a file), and builds all its tables with `bin/rails db:prepare`. `render.yaml` and the Docker and other-host steps no longer assume SQLite. The engine specs can run on PostgreSQL with `SPEC_DATABASE_URL`. MySQL not yet checked.
- **commerce: "Color map" link in the admin menu.**
- **commerce: PayPal.** A PayPal button beside the card button when `PAYPAL_CLIENT_ID` and `PAYPAL_CLIENT_SECRET` are set. Money is taken (or held, for supplier items) and the order is made as for a card; confirm, cancel a hold and refund all work through PayPal. Run the commerce upgrade and `db:migrate`.
- **commerce: color palette and color map.** The shop's own colors, grouped, and a screen to say which are offered in which source (a maker, a material): in stock, special order or not offered, with a shade per source. A product's choice list can use `@palette`, `@palette:Group`, `@palette/Source` or both.
- **commerce: spreadsheet import and export of colors and the color map** (CSV, one row per color, one column per material, maker or supplier), with a check before anything is saved.
- **commerce: materials per product** with a note each. A buyer picks one; the colors offered narrow to it. A special-order choice goes to a prefilled quote request, not the cart.
- **commerce: quote requests** take a phone number (required unless the owner turns that off), a material and the product.
- **commerce: owner settings** for the name of the first choice ("Material", "Maker"), whether a phone is required on a quote, and the most colors a quote can name.
- **commerce: personalization "both"** (choice lists and a typed box on one product).

## 0.1.0

First tagged release. Six engines you mount in a generated Rails app:

- **auth**: the owner's sign-in, roles (super admin, admin, editor) and a team screen.
- **pages**: static pages, menu, home page, coming-soon switch, media, redirects, sitemap and robots, and business details (phone, address, hours) shown on every page and sent to search engines as local-business data.
- **posts**: a blog with an editor, WordPress import, an ideas inbox, optional first drafts and reminders.
- **commerce**: products and variants, cart, Stripe Checkout, made-to-order, supplier and stocked items, shipping, tax and discount codes, refunds, reviews, quote requests, Pirate Ship export, a JSON API, and search title, description and product data for each product.
- **booking**: visit requests (the default: name and phone, the owner calls back) or time slots.
- **try-on**: upload a photo and see a product on it.

Every engine has an install generator and an upgrade generator that is safe to run twice.
