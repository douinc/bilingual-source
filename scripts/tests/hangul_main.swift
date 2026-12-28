import Foundation

/// Types the keys and returns the text, the way the keyboard applies each step.
func type(_ keys: String, backspaces: Int = 0) -> String {
    var composer = HangulComposer()
    var text = ""
    for key in keys {
        if key == "<" {
            if let step = composer.backspace() {
                text.removeLast()
                text += step.composing
            } else if !text.isEmpty {
                text.removeLast()
            }
            continue
        }
        guard HangulComposer.isJamo(key) else {
            composer.reset()
            text.append(key)
            continue
        }
        let before = composer.composing
        let step = composer.input(key)
        text.removeLast(before.count)
        text += step.committed + step.composing
    }
    return text
}

var failed = 0
func check(_ keys: String, _ want: String) {
    let got = type(keys)
    if got != want {
        failed += 1
        print("FAIL \(keys) → \(got), want \(want)")
    }
}

check("ㅇㅏㄴㄴㅕㅇㅎㅏㅅㅔㅇㅛ", "안녕하세요")
check("ㄱㅏㄱㅏ", "가가")
check("ㄱㅏㄱㄱㅏ", "각가")
check("ㄷㅏㄹㄱ", "닭")
check("ㄷㅏㄹㄱㅏ", "달가")
check("ㄷㅏㄹㄱㅇㅣ", "닭이")
check("ㅇㅗㅏ", "와")
check("ㅇㅜㅓㄴ", "원")
check("ㅇㅡㅣㅅㅏ", "의사")
check("ㄱㄱ", "ㄱㄱ")
check("ㅋㅋㅋ", "ㅋㅋㅋ")
check("ㅏㅏ", "ㅏㅏ")
check("ㅗㅏ", "ㅘ")
check("ㄲㅏㄲ", "깎")
check("ㅇㅣㅆㄷㅏ", "있다")
check("ㄱㅏㅃ", "가ㅃ")
check("ㅇㅓㅂㅅㅇㅓ", "없어")
check("ㅇㅓㅂㅅㄷㅏ", "없다")
check("ㅎㅏㄴ ㄱㅡㄹ", "한 글")
check("ㅁㅣㅌㅣㅇ", "미팅")
check("ㄷㅏㄹㄱ<", "달")
check("ㄷㅏㄹㄱ<<", "다")
check("ㄷㅏㄹㄱ<<<", "ㄷ")
check("ㄷㅏㄹㄱ<<<<", "")
check("ㅇㅗㅏ<", "오")
check("ㄱㅏㄴㅏ<", "가ㄴ")
check("ㄱㅏㄴㅏ<<", "가")
check("ㄱㅏ ㄴ<<", "가")
check("ㅇㅙ", "왜")
check("ㄱㅗㅐㄴ", "괜")
check("ㅂㅞㄹㄱ", "뷁")
print(failed == 0 ? "hangul: all passed" : "hangul: \(failed) failed")
exit(failed == 0 ? 0 : 1)
