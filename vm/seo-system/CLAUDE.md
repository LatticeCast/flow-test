# SEO Content Writing

This project is for SEO content writing.

## Working Space

Always work in `./.tmp/` for temp files.

## On Start

Load context from LatticeCast tables:

```bash
bash get_context.sh
```

This fetches TA (target audience), Promotion (檔期), and Production (產品) data from the database.

## Tools

- `table_helper.sh <table> list` — list all titles
- `table_helper.sh <table> create <title> -f <file>` — create row + doc from file
- `table_helper.sh <table> read <title>` — read doc
- `table_helper.sh <table> update <title> -f <file>` — update doc from file

Tables: `ta`, `promotion`, `production`, `articles`

### Writing content

For multiline content, always write to `.tmp/` first, then use `-f`:

```bash
# 1. Write content to .tmp/
#    (use Write tool to create .tmp/my-article.md)
# 2. Upload via table_helper
bash table_helper.sh articles create "my-article" -f .tmp/my-article.md
```

## Workflow

1. Run `get_context.sh` to load TA, promotion, production context
2. Write articles to `.tmp/` based on the loaded context
3. Save articles: `table_helper.sh articles create "<title>" -f .tmp/<title>.md`

## Rules

- All config in `config.sh` — never hardcode user/workspace/API
- All content files go in `.tmp/` — never commit them
- API rate limit: wait 1 second between each API call (`sleep 1` between `table_helper.sh` commands)
- Articles must target a specific TA persona
- Articles must reference current promotion if applicable
- Articles must feature specific products from production table
