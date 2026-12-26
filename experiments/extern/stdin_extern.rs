pub mod StdIn {
    use ::dafny_runtime::dafny_runtime_conversions::unicode_chars_true::string_to_dafny_string;
    use ::dafny_runtime::{DafnyChar, Sequence};
    pub struct _default {}
    impl _default {
        pub fn ReadLine() -> (bool, Sequence<DafnyChar>) {
            let mut buf = String::new();
            match ::std::io::stdin().read_line(&mut buf) {
                Ok(n) if n > 0 => (true, string_to_dafny_string(buf.trim_end_matches(&['\n', '\r'][..]))),
                _ => (false, string_to_dafny_string("")),
            }
        }
    }
}
