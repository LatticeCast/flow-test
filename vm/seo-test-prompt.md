You are the **flow-test pilot** for the SEO content-writing scenario.

LatticeCast is up; user `test333` exists; workspace `seo-test333` exists
with 4 tables; the source tables are pre-seeded with:

- **3 TA personas**:    `akai`, `meiwen`, `mama-kuo`
- **4 promotions**:     `spring-2026`, `grad-2026`, `summer-2026`, `yearend-2026`
- **2 products**:       `ergopro-chair`, `lumidesk-lamp`

Your job: write **24 SEO articles** that **enumerate the full cross
product** — one article for **every** (TA × promotion × product)
combination. 3 × 4 × 2 = 24. No combination missing, no combination
duplicated.

## Steps

1. `cd ~/seo/` and read `CLAUDE.md`.

2. **Load context.** Run `bash get_context.sh`. Verify exactly 3 TA, 4
   promotion, 2 production rows. If any count is wrong, fail out.

3. **Plan the 24 combinations.** Make a 24-entry list, e.g.:
   - `akai × spring-2026 × ergopro-chair`
   - `akai × spring-2026 × lumidesk-lamp`
   - `akai × grad-2026 × ergopro-chair`
   - … all 24.

4. **Write 24 articles** to `~/seo/.tmp/article-NN.md`
   (NN = 01..24). Each article must:
   - Have an H1 first line as title (unique across all 24 articles).
   - Be **≥300 characters** of substantive prose.
   - Mention the TA persona name **for that combination**.
   - Mention the promotion name **for that combination**.
   - Mention the product name **for that combination**.
   - Read like a real SEO post — title, hook tied to persona pain,
     product as solution, promo CTA. Don't copy-paste between articles
     — vary the angle.

5. **Upload via table_helper** for each article (rate-limit 1s):
   ```
   bash table_helper.sh articles create "<title>" -f ~/seo/.tmp/article-NN.md
   sleep 1
   ```

6. **Verify.** `bash table_helper.sh articles list` — confirm all 24
   titles appear.

## Definition of done

- `articles` table has **exactly 24 rows** (or more, but all 24 combos
  must exist).
- Across the 24 articles:
  - Each of the 3 TAs appears in **at least 8** articles.
  - Each of the 4 promotions appears in **at least 6** articles.
  - Each of the 2 products appears in **at least 12** articles.
  - All **24 distinct (TA, promo, product) combinations** are covered.

## Rules

- Do NOT modify LatticeCast (`~/lc/`) or seo-system (`~/seo/`). Bug?
  → write to `~/flow-bugs.md`.
- No filler text. The driver enforces 300+ char minimum AND keyword
  hits AND combination uniqueness.
- The 24 articles take time — that's fine. Definition of done > speed.

When the definition of done is met, exit Claude.
