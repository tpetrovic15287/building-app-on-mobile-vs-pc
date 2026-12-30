# Table tennis club site

- `index.html`: clickable demo with sample data, saved only in the browser.
- `klub/`: the live site with real accounts (static files, served by GitHub Pages).
- `klub-stari/`: the live site's earlier look, kept for reference. It uses the same real database.
- `novi-dizajn/`: second demo with a more modern look. Same features as the live site, with `mock.js` in place of the database.
- `fotoklub/`: demo for a photography club: gallery, blind monthly contest, outings, gear loans. Sample data only, saved in the browser. The sample photos come from Unsplash; their authors are listed in `fotoklub/app.js`.
- `supabase/setup.sql`: the database for the live site.

## Setting up the live site

1. Create a Supabase project in an EU region.
2. In the SQL Editor, run all of `supabase/setup.sql` once.
3. In the email sign-in settings, turn off "Confirm email" (an admin approves each account instead) and set the minimum password length to 8.
4. Put the project URL and the **publishable** key in `klub/config.js`. Never put a secret or `service_role` key in this repository.
5. Register on the live site, then run `select private.make_admin('your email');` in the SQL Editor.
6. For password reset emails, set up custom SMTP, and set the Site URL and a Redirect URL to the address of the live site.

## Changing the live site

Run `./stamp.sh` after changing files in `klub/`, `klub-stari/`, `novi-dizajn/` or `fotoklub/`, before committing.
