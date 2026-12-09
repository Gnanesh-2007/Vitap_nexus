use crate::api::vtop::client::auth::read_body;
use crate::api::vtop::parser::credits_parser::{parse_baskets, parse_credits, CreditBasket, CreditCategory};
use crate::api::vtop::{vtop_client::VtopClient, vtop_errors::VtopError, vtop_errors::VtopResult};
use chrono::Utc;

impl VtopClient {
    /// The signed-in student's credits per category. Only ever asks for the
    /// session's own register number.
    pub(crate) async fn get_credit_distribution(&mut self) -> VtopResult<Vec<CreditCategory>> {
        if !self.session.is_authenticated() {
            return Err(VtopError::SessionExpired);
        }
        let url = format!(
            "{}/vtop/academics/common/CreditsDistributionDetails",
            self.config.base_url
        );
        let body = format!(
            "_csrf={}&registerNumber={}&authorizedID={}&x={}",
            self.session.get_csrf_token().ok_or(VtopError::SessionExpired)?,
            self.username,
            self.username,
            Utc::now().timestamp_millis(),
        );
        let res = self.post_form_with_session_retry(url, body).await?;
        Ok(parse_credits(&read_body(res).await?))
    }

    /// The baskets of one category: what VTOP's "+" button loads.
    pub(crate) async fn get_credit_baskets(&mut self, option: &str) -> VtopResult<Vec<CreditBasket>> {
        if !self.session.is_authenticated() {
            return Err(VtopError::SessionExpired);
        }
        if !["UC", "PC", "PE", "UE"].contains(&option) {
            return Err(VtopError::ParseError("Unknown credit category".to_string()));
        }
        // "Distibution" is VTOP's own spelling. Only the session's own register number is sent.
        let url = format!(
            "{}/vtop/common/getBasketDistibution/?regOption={}&registerNumber={}&authorizedID={}&x={}&_csrf={}",
            self.config.base_url,
            option,
            self.username,
            self.username,
            Utc::now().timestamp_millis(),
            self.session.get_csrf_token().ok_or(VtopError::SessionExpired)?,
        );
        let res = self.post_form_with_session_retry(url, String::new()).await?;
        Ok(parse_baskets(&read_body(res).await?))
    }
}
