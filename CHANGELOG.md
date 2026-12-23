# Changelog

## 0.1.0

First tagged release. Six engines you mount in a generated Rails app:

- **auth**: the owner's sign-in, roles (super admin, admin, editor) and a team screen.
- **pages**: static pages, menu, home page, coming-soon switch, media, redirects, sitemap and robots, and business details (phone, address, hours) shown on every page and sent to search engines as local-business data.
- **posts**: a blog with an editor, WordPress import, an ideas inbox, optional first drafts and reminders.
- **commerce**: products and variants, cart, Stripe Checkout, made-to-order, supplier and stocked items, shipping, tax and discount codes, refunds, reviews, quote requests, Pirate Ship export, a JSON API, and search title, description and product data for each product.
- **booking**: visit requests (the default: name and phone, the owner calls back) or time slots.
- **try-on**: upload a photo and see a product on it.

Every engine has an install generator and an upgrade generator that is safe to run twice.
