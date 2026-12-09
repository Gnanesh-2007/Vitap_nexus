use scraper::{Html, Selector};
use serde::Serialize;

/// One row of VTOP's Credits Distribution table.
#[derive(Debug, Serialize, PartialEq)]
pub struct CreditCategory {
    pub category: String,
    pub total: f32,
    pub earned: f32,
}

/// Reads rows of the form `Sl.No | Category | Total | Earned | View`. An earned
/// value of "-" means none yet. Header and unrelated rows are skipped.
pub fn parse_credits(html: &str) -> Vec<CreditCategory> {
    let doc = Html::parse_document(html);
    let rows = Selector::parse("tr").unwrap();
    let cells = Selector::parse("td").unwrap();
    doc.select(&rows)
        .filter_map(|row| {
            let td: Vec<String> = row
                .select(&cells)
                .map(|c| c.text().collect::<String>().split_whitespace().collect::<Vec<_>>().join(" "))
                .collect();
            if td.len() < 4 || td[1].is_empty() {
                return None;
            }
            Some(CreditCategory {
                category: td[1].clone(),
                total: td[2].parse().ok()?,
                earned: td[3].parse().unwrap_or(0.0),
            })
        })
        .collect()
}

/// One basket inside a category.
#[derive(Debug, Serialize, PartialEq)]
pub struct CreditBasket {
    pub name: String,
    pub minimum: f32,
    pub earned: f32,
    pub remaining: f32,
}

/// Reads the table headed `Basket Name | Minimum | Earned | Remaining`.
pub fn parse_baskets(html: &str) -> Vec<CreditBasket> {
    let doc = Html::parse_document(html);
    let tables = Selector::parse("table").unwrap();
    let rows = Selector::parse("tr").unwrap();
    let cells = Selector::parse("td").unwrap();
    // the innermost such table: the basket table may sit inside the category table
    let Some(table) = doc.select(&tables).find(|t| {
        t.select(&tables).next().is_none() && t.text().collect::<String>().contains("Basket Name")
    }) else {
        return Vec::new();
    };
    table
        .select(&rows)
        .filter_map(|row| {
            let td: Vec<String> = row
                .select(&cells)
                .map(|c| c.text().collect::<String>().split_whitespace().collect::<Vec<_>>().join(" "))
                .collect();
            if td.len() < 4 || td[0].is_empty() {
                return None;
            }
            Some(CreditBasket {
                name: td[0].clone(),
                minimum: td[1].parse().ok()?,
                earned: td[2].parse().unwrap_or(0.0),
                remaining: td[3].parse().unwrap_or(0.0),
            })
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_baskets_from_the_nested_table() {
        let html = "<table><tr><td>1.</td><td>University Core</td><td>89</td><td>65.0</td></tr><tr><td>\
            <table><tr><th>Basket Name</th><th>Minimum Credits</th></tr>\
            <tr><td>English Basket</td><td>6</td><td>6.0</td><td>0.0</td></tr></table></td></tr></table>";
        let b = parse_baskets(html);
        assert_eq!(b.len(), 1);
        assert_eq!(b[0].name, "English Basket");
        assert_eq!(b[0].minimum, 6.0);
    }

    #[test]
    fn reads_categories_and_treats_dash_as_zero() {
        let html = "<table><tr><th>Sl.No.</th><th>Category</th></tr>\
            <tr><td>1.</td><td> University\n Core </td><td>89</td><td>65.0</td><td></td></tr>\
            <tr><td>4.</td><td>University Elective</td><td>9</td><td>-</td><td></td></tr></table>";
        let rows = parse_credits(html);
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].category, "University Core");
        assert_eq!(rows[0].earned, 65.0);
        assert_eq!(rows[1].earned, 0.0);
    }
}
