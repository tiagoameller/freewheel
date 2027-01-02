# Freewheel

An English cycling photoblog built with Jekyll 4.4. The homepage opens a random ride (this needs JavaScript), and the menu also links to the latest ride, the archive and the logbook, which shows weekly, monthly and yearly activity from a Ride with GPS widget (this needs JavaScript and loads from ridewithgps.com). Each photo has its own permanent page with a full-size web view, date, place, optional Wikiloc link and chronological navigation. The archive groups thumbnails by year. Change the name and subtitle in `_config.yml`.

## First run on Linux Mint or Ubuntu

Use your existing rbenv installation with a current Ruby 3.3 patch release. Run these commands in the directory containing this README.

```sh
sudo apt install build-essential libimage-exiftool-perl imagemagick curl unzip
gem install bundler
bundle install
bin/places
```

The last command downloads the [GeoNames cities1000 dataset](https://download.geonames.org/export/dump/) once. Run it again to refresh. Keep the footer attribution for GeoNames data under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The lookup itself runs offline.

## Add a ride

Use the direct CLI to manage a ride by date:

```sh
bin/ride create 2026-05-12 /path/to/photo.jpg https://www.wikiloc.com/trails/example
bin/ride update 2026-05-12 /path/to/new-photo.jpg
bin/ride update 2026-05-12 https://www.wikiloc.com/trails/example
bin/ride update 2026-05-12 /path/to/new-photo.jpg https://www.wikiloc.com/trails/example
bin/ride delete 2026-05-12
```

The route is optional on creation. On update, omitted values remain unchanged; updating a picture preserves the entry's location, date, sort order, and permanent URL. Pictures are copied, not moved, and replacements are also archived. Creation uses the supplied date rather than the photo's capture date, and needs city/place tags or GPS to determine the location. The capture time is used for sorting when available, otherwise midnight is used. A date must not already have a ride when creating one. If existing imports have multiple rides on a date, update and delete refuse to choose one and list the matching files. Deleting a ride also deletes its archived originals, if present. Back up `originals/` separately.

Alternatively, import a batch from the inbox:

1. Copy your original to `inbox/`, for example `inbox/Tramuntana.jpg`. For a route, add `inbox/Tramuntana.txt` containing just the full HTTPS Wikiloc route URL. Match the filename stem exactly. Use a distinct stem for each photo.
2. Run `bin/preview` and open [localhost:4000](http://localhost:4000). Stop with Ctrl+C. Run it again for a new batch. To import without starting a server, run `bin/import`. To preview already imported photos while resolving errors, run `bundle exec jekyll serve`.
3. Check each label and link. You can edit the location in the generated file under `site/_rides/YYYY/` and add a descriptive field such as `alt: "Gravel road through olive trees"` between the two lines of dashes. To add a route later, insert a quoted `route` field here. Only use trusted HTTPS links.
4. Back up `originals/` separately. Originals and optional text files move together to `originals/YYYY/YYYY-MM-DD-fingerprint/`. Git ignores this directory, the inbox and the lookup cache. Only the resized JPEGs, thumbnails and entry files are needed to rebuild the site. Public repositories expose entry source, including capture time. Review photos and route links for sensitive locations before pushing.

JPEG is recommended. PNG, TIFF, WebP and HEIC depend on your ImageMagick codecs. The importer reads DateTimeOriginal or CreateDate in camera time, prefers embedded city/place tags and otherwise labels the nearest GeoNames town by GPS. The nearest town can be across a border. No coordinates are included in the entry. Web copies are auto-oriented, resized and stripped of metadata.

Duplicate files, missing metadata, invalid links and conversion failures leave the affected input in place. The importer also rejects photos whose capture date already has a ride, or is shared by another picture in the inbox; all pictures with a shared date remain in the inbox. Other valid photos can still import. Resolve errors before rerunning. For missing metadata, use a copy and fill in known facts, for example:

```sh
exiftool -DateTimeOriginal='2026:05:12 15:30:00' -XMP:City='Maó' inbox/Tramuntana.jpg
```

ExifTool keeps a backup with suffix _original. Move that backup somewhere safe. The importer ignores unrelated files and standalone text files. A changed image has a different fingerprint.

## First deployment

1. Create an empty GitHub repository called `freewheel` with no initial files. Choose public for GitHub Free. The published website will be public.
2. Open the repository's **Settings → Pages → Build and deployment → Source** and select **GitHub Actions**. If the setting is unavailable until your first push, make the push below, select the source, then use **Actions → Publish photoblog → Run workflow**.
3. Replace YOUR-USERNAME below with your GitHub account. Use the SSH remote if you already use SSH for GitHub. Include Gemfile.lock from bundle install so CI uses the same versions. Check the staged list before committing.

```sh
git init -b main
git add .github .gitignore Gemfile Gemfile.lock README.md _config.yml bin lib site inbox/.gitkeep
git diff --cached --stat
git commit -m "Start cycling photoblog"
git remote add origin git@github.com:YOUR-USERNAME/freewheel.git
git push -u origin main
```

4. Check the deployment URL under **Actions**. Normally it starts at `https://YOUR-USERNAME.github.io/freewheel/`. The workflow reads the Pages base path automatically. GitHub only builds the site from committed files. It never needs the private archive or GeoNames download.

## Connect your domain

1. Verify ownership in your GitHub account's **Settings → Pages → Add a domain** using GitHub's TXT record. Keep the TXT record. See [domain verification](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/verifying-your-custom-domain-for-github-pages).
2. In the repository's **Settings → Pages → Custom domain**, enter the hostname alone, for example `rides.example.com`, and save it before pointing DNS at GitHub. A custom Actions workflow does not require a CNAME file in the project.
3. At your DNS provider choose the matching option below. Replace example.com and YOUR-USERNAME. Preserve unrelated mail and verification records. Check for an existing website before replacing any records.

| Desired address | Type | Host | Target |
| --- | --- | --- | --- |
| rides.example.com | CNAME | rides | YOUR-USERNAME.github.io |
| example.com | A | @ | 185.199.108.153 |
| example.com | A | @ | 185.199.109.153 |
| example.com | A | @ | 185.199.110.153 |
| example.com | A | @ | 185.199.111.153 |

For a subdomain use only the first row. The CNAME target contains no protocol or repository path. For the apex use all four A records. To also serve www, add a CNAME for www pointing to YOUR-USERNAME.github.io. Avoid wildcard DNS. Check conflicting AAAA records against [GitHub's DNS instructions](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site).

4. Allow up to 24 hours for DNS and certificate provisioning. Once the domain passes the DNS check, rerun **Actions → Publish photoblog → Run workflow** so asset URLs use the new root. Enable **Enforce HTTPS** in Pages when available. Check the homepage, an older photo and the archive on the custom domain.

## Later updates

After adding files and reviewing the preview, stop the server and run:

```sh
git add site
git diff --cached --stat
git commit -m "Add new rides"
git push
```

Every push to main republishes the site. For a local production build run `bundle exec jekyll build`. Only `_site/` is deployed.

## Photograph copyright

© 2026 Tiago Ameller. All photographs reserved. Please contact me before reproducing them.
