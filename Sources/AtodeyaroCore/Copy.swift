/// Everything the app says, in the same voice as the web app.
public enum Copy {
    public static let appName = "あとでやろメモ"
    public static let todayTop = "今日の3つ"
    public static func remaining(_ count: Int) -> String { "残り\(count)" }
    public static let empty = "いまは何もない"
    public static let emptyHint = "思いついたら下にどうぞ"
    public static let organizing = "整理中"
    public static let loading = "読み込み中…"

    public static let composerPlaceholder = "メモする…"
    public static let send = "送信"
    public static let saved = "メモった"
    public static let notSaved = "このMacに保存できなかった。もう一度やってみて"
    public static let givenBack = "長すぎるか、送れない内容だった。下に戻したので直してみて"
    public static func charsOver(_ count: Int) -> String { "\(count)文字オーバー" }

    public static func unsent(_ count: Int) -> String { "まだ送れていないメモが\(count)件。つながったら送る" }
    public static let offline = "つながらない。前に見た内容のまま"
    public static let offlineNothing = "つながらない。ネットを確認して"
    public static let serverTrouble = "サーバーの調子が悪いみたい。少ししてから開き直して"
    public static let wrongAnswer = "アプリから思っていない返事が来た。接続先を確認して"

    public static let openMemo = "ブラウザで開く"
    public static let menu = "メニュー"
    public static let openWeb = "ブラウザで全部見る"
    public static let launchAtLogin = "Macの起動時に開く"
    public static let changeConnection = "接続先を変える…"
    public static let quit = "終了"

    public static let setupTitle = "メモにつなぐ"
    public static let addressLabel = "アプリのURL"
    public static let addressPlaceholder = "https://…vercel.app"
    public static let tokenLabel = "API_TOKEN"
    public static let tokenPlaceholder = "iPhoneのショートカットと同じもの"
    public static let tokenNote = "トークンはこのMacのキーチェーンにだけ保存される"
    public static let connect = "つなぐ"
    public static let cancel = "やめる"
    public static let addressUnreadable = "URLが読み取れない。ブラウザのアドレスをそのまま貼って"
    public static let addressNotHTTPS = "https:// で始まるURLにして"
    public static let tokenMissing = "API_TOKENを入れて"
    public static let tokenWrong = "トークンがちがう"
    public static let tokenStale = "トークンが使えなくなった。新しいものを入れて"
    public static let notThisApp = "このURLに「あとでやろメモ」が見つからない"
    public static let cannotReach = "つながらなかった。URLとネットを確認して"
    public static let serverTroubleSetup = "サーバーの調子が悪いみたい。少ししてからもう一度"
    public static let keychainFailed = "キーチェーンに保存できなかった。もう一度やってみて"
}
