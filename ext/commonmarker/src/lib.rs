//! Optional Comrak backend for Commonmarker 2.3.2. The Ruby gem validates
//! and normalizes its options. No Ruby VALUE or arena pointer crosses the ABI.
use comrak::arena_tree::NodeEdge;
use comrak::nodes::{AstNode, ListType, NodeValue};
use comrak::plugins::syntect::SyntectAdapter;
use comrak::{
    format_commonmark, format_html_with_plugins, parse_document, Arena, Options, Plugins,
};
use serde_json::{json, Value};
use std::ffi::c_void;

const MAX_OUTPUT: usize = 128 << 20;

fn options(input: &Value) -> Result<Options<'static>, String> {
    let mut out = Options::default();
    macro_rules! flags {
        ($group:ident, $($name:ident),+ $(,)?) => {
            $(if let Some(value) = input[stringify!($group)].get(stringify!($name)) {
                out.$group.$name = value.as_bool().ok_or_else(|| format!("expected a boolean for {}", stringify!($name)))?;
            })+
        };
    }
    flags!(parse, smart, relaxed_tasklist_matching, relaxed_autolinks);
    flags!(
        render,
        hardbreaks,
        github_pre_lang,
        full_info_string,
        escape,
        sourcepos,
        escaped_char_spans,
        ignore_setext,
        ignore_empty_links,
        gfm_quirks,
        prefer_fenced,
        tasklist_classes
    );
    flags!(
        extension,
        strikethrough,
        tagfilter,
        table,
        autolink,
        tasklist,
        superscript,
        footnotes,
        description_lists,
        multiline_block_quotes,
        math_dollars,
        math_code,
        shortcodes,
        wikilinks_title_before_pipe,
        wikilinks_title_after_pipe,
        underline,
        spoiler,
        greentext,
        subscript,
        alerts,
        cjk_friendly_emphasis
    );
    out.render.unsafe_ = input["render"]["unsafe"].as_bool().unwrap_or(false);
    if let Some(width) = input["render"].get("width") {
        out.render.width = width
            .as_u64()
            .ok_or("expected a non-negative rendering width")? as usize;
    }
    out.parse.default_info_string = input["parse"]["default_info_string"]
        .as_str()
        .map(str::to_owned);
    let ext = &input["extension"];
    out.extension.header_ids = ext["header_ids"].as_str().map(str::to_owned);
    out.extension.front_matter_delimiter = ext["front_matter_delimiter"]
        .as_str()
        .filter(|v| !v.is_empty())
        .map(str::to_owned);
    Ok(out)
}

// A flat preorder traversal can represent arbitrarily deep input without
// recursive JSON objects or a long-lived allocation in the host library.
fn tree<'a>(root: &'a AstNode<'a>) -> Result<String, String> {
    let mut depth: usize = 0;
    let mut nodes = Vec::new();
    for edge in root.traverse() {
        let node = match edge {
            NodeEdge::Start(n) => n,
            NodeEdge::End(_) => {
                depth -= 1;
                continue;
            }
        };
        if nodes.len() >= 1_000_000 {
            return Err("too many Markdown nodes".into());
        }
        let data = node.data.borrow();
        let pos = data.sourcepos;
        let at = [
            pos.start.line,
            pos.start.column,
            pos.end.line,
            pos.end.column,
        ];
        use NodeValue::*;
        let mut props = Value::Null;
        let tag = match &data.value {
            Document => "document",
            FrontMatter(_) => "frontmatter",
            BlockQuote => "block_quote",
            List(list) => {
                props = json!({"list_start": list.start, "list_tight": list.tight,
                    "list_type": if list.list_type == ListType::Bullet { "bullet" } else { "ordered" }});
                "list"
            }
            Item(_) => "item",
            TaskItem(_) => "taskitem",
            DescriptionList => "description_list",
            DescriptionItem(_) => "description_item",
            DescriptionTerm => "description_term",
            DescriptionDetails => "description_details",
            CodeBlock(code) => {
                props = json!({"string_content": code.literal, "fence_info": code.info});
                "code_block"
            }
            HtmlBlock(code) => {
                props = json!({"string_content": code.literal});
                "html_block"
            }
            Paragraph => "paragraph",
            Heading(h) => {
                props = json!({"header_level": h.level});
                "heading"
            }
            ThematicBreak => "thematic_break",
            FootnoteDefinition(_) => "footnote_definition",
            FootnoteReference(_) => "footnote_reference",
            Table(_) => "table",
            TableRow(_) => "table_row",
            TableCell => "table_cell",
            Text(s) => {
                props = json!({"string_content": s});
                "text"
            }
            SoftBreak => "softbreak",
            LineBreak => "linebreak",
            Code(c) => {
                props = json!({"string_content": c.literal});
                "code"
            }
            HtmlInline(s) => {
                props = json!({"string_content": s});
                "html_inline"
            }
            Raw(_) => "raw",
            Emph => "emph",
            Strong => "strong",
            Strikethrough => "strikethrough",
            Superscript => "superscript",
            Link(link) | Image(link) => {
                props = json!({"url":link.url, "title":link.title});
                if matches!(data.value, Link(_)) {
                    "link"
                } else {
                    "image"
                }
            }
            ShortCode(_) => "shortcode",
            Math(_) => "math",
            MultilineBlockQuote(_) => "multiline_block_quote",
            Escaped => "escaped",
            WikiLink(_) => "wikilink",
            Underline => "underline",
            Subscript => "subscript",
            SpoileredText => "spoilered_text",
            EscapedTag(_) => "escaped_tag",
            Alert(_) => "alert",
        };
        nodes.push((depth, tag, at, props));
        depth += 1;
    }
    serde_json::to_string(&nodes).map_err(|e| e.to_string())
}

fn render(input: &[u8]) -> Result<String, String> {
    if input.is_empty() {
        return Ok("comrak/0.41.0".into());
    }
    let request: Value = serde_json::from_slice(input).map_err(|e| e.to_string())?;
    let source = request["text"].as_str().ok_or("missing Markdown text")?;
    let parse = options(&request["parse"])?;
    let arena = Arena::new();
    let root = parse_document(&arena, source, &parse);
    let mode = request["op"].as_str().ok_or("missing operation")?;
    if mode == "parse" {
        return tree(root);
    }
    let index = request["index"].as_u64().unwrap_or(0) as usize;
    let node = root
        .descendants()
        .nth(index)
        .ok_or("unknown Markdown node")?;
    let opts = options(&request["options"])?;
    let mut out = Vec::new();
    if mode == "commonmark" {
        format_commonmark(node, &opts, &mut out).map_err(|e| e.to_string())?;
    } else if mode == "html" {
        let highlight = &request["plugins"]["syntax_highlighter"];
        if highlight["path"]
            .as_str()
            .is_some_and(|path| !path.is_empty())
        {
            return Err("external syntax theme paths are unsupported".into());
        }
        let mut plugins = Plugins::default();
        let custom;
        static DEFAULT: std::sync::OnceLock<SyntectAdapter> = std::sync::OnceLock::new();
        if let Some(name) = highlight["theme"].as_str() {
            let adapter = if name == "base16-ocean.dark" {
                DEFAULT.get_or_init(|| SyntectAdapter::new(Some("base16-ocean.dark")))
            } else {
                if !name.is_empty()
                    && !syntect::highlighting::ThemeSet::load_defaults()
                        .themes
                        .contains_key(name)
                {
                    return Err(format!("theme `{name}` does not exist"));
                }
                custom = SyntectAdapter::new((!name.is_empty()).then_some(name));
                &custom
            };
            plugins.render.codefence_syntax_highlighter = Some(adapter);
        }
        format_html_with_plugins(node, &opts, &mut out, &plugins).map_err(|e| e.to_string())?;
    } else {
        return Err("unknown Markdown operation".into());
    }
    String::from_utf8(out).map_err(|e| e.to_string())
}

type SendReply = extern "C" fn(*mut c_void, i32, *const u8, usize);

/// # Safety
/// Input stays readable for the duration of the call. The host supplies
/// valid context and copies the reply synchronously before returning.
#[no_mangle]
pub unsafe extern "C" fn br_commonmarker_v1(
    input: *const u8,
    len: usize,
    ctx: *mut c_void,
    send: SendReply,
) {
    let result = std::panic::catch_unwind(|| {
        if len > 32 << 20 {
            return Err("Markdown request exceeds 32 MiB".into());
        }
        let bytes = if len == 0 {
            &[]
        } else {
            if input.is_null() {
                return Err("missing Markdown input".into());
            }
            unsafe { std::slice::from_raw_parts(input, len) }
        };
        render(bytes)
    });
    let (status, message) = match result {
        Ok(Ok(value)) if value.len() <= MAX_OUTPUT => (0, value),
        Ok(Ok(_)) => (1, "Markdown output exceeds 128 MiB".to_string()),
        Ok(Err(err)) => (1, err),
        Err(_) => (2, "Comrak rendering failed".to_string()),
    };
    send(ctx, status, message.as_ptr(), message.len());
}
