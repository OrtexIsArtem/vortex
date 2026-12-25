// The page in Japanese. The app itself speaks English and Ukrainian, so its own words stay English here.
import { en } from './en';
import type { Copy } from './types';

export const ja: Copy = {
  meta: {
    title: 'Vortex — 無料・オープンソースのMacBookノッチ活用アプリ',
    description:
      'VortexはMacBookのノッチを道具箱に変えるMacアプリです。タイマー、クリップボード履歴、ファイルの一時置き場、OCRで画面から作るタスクと文字のコピー、Claude Code用のキー管理を備えています。無料のオープンソースです。',
    imageAlt: 'MacBookのノッチと、そこへ渦を巻いて流れ込む光の筋。その下にVortexのロゴ',
  },
  skip: '本文へスキップ',
  menu: {
    ...en.menu,
    home: 'Vortexのトップへ',
    nav: [
      { ...en.menu.nav[0], label: '機能' },
      { ...en.menu.nav[1], label: 'プライバシー' },
      { ...en.menu.nav[2], label: 'オープンソース' },
      { ...en.menu.nav[3], label: 'よくある質問' },
    ],
    navLabel: 'セクション',
    open: 'メニュー',
    download: 'ダウンロード',
    language: '言語',
  },
  notch: {
    open: 'Vortexのデモを開く',
    close: 'Vortexのデモを閉じる',
    window: 'Vortexのデモ',
    hint: 'ノッチにポインタを合わせてください',
    hintTouch: 'ノッチをタップしてください',
  },
  hero: {
    ...en.hero,
    eyebrow: '無料・オープンソースのMacBookノッチ活用アプリ · macOS 14以降 · Appleシリコン',
    tagline: 'MacBookのノッチを、仕事道具に。',
    lead: 'タイマー、クリップボード履歴、ファイルの一時置き場、画面から作るタスク、画面の文字のコピー、そしてClaude Codeが値を見ないまま使えるキー。必要な機能だけを追加して、Homeも好きな配置に。ポインタを合わせるだけで開きます。',
    download: 'Mac版をダウンロード',
    star: 'GitHubでスターを付ける',
    note: (version: string) => `バージョン${version} · 無料 · GPLv3ライセンス`,
  },
  timer: {
    ...en.timer,
    title: (clock: string, paused: boolean) => `${clock}${paused ? ' · 一時停止中' : ''} · Vortex`,
    titleUp: '時間です · Vortex',
    left: (minutes: number) => `残り${minutes}分`,
  },
  demo: { ...en.demo, note: '朝会の前にビルドを出す' },
  chapter: {
    pause: 'デモを一時停止',
    play: 'デモを再生',
  },
  open: {
    title: 'ノッチにポインタを合わせる。',
    titleQuiet: 'Vortexが開く。',
    body: 'ポインタがノッチに来ると、そこからウインドウが広がります。上にはタイマー、その下にはコピーした項目とファイル。ポインタを離せば、元に収まります。',
  },
  features: {
    title: '必要なものだけを。',
    titleQuiet: 'いつでも変えられる。',
    text: '使う機能はセットアップのときに選び、あとから追加も削除もできます。**追加していない機能は動作せず**、Vortexがその機能のために許可を求めることもありません。',
    more: '詳しく見る',
    agents: {
      ...en.features.agents,
      title: 'Claude Codeへの返事は、ノッチから。',
      body: 'Claudeが質問したり、許可を求めたりすると、ノッチからカードが出てきます。答えをクリックすれば、Claudeは作業に戻ります。',
    },
    ukraine: {
      label: 'ウクライナ向け',
      title: '空襲警報と計画停電。',
      body: 'いまどこに警報が出ているか、自分の地域は対象か、予定では電気がいつ止まり、いつ戻るか。サイレンや公式アプリの代わりになるものではありません。',
    },
    timer: {
      ...en.features.timer,
      title: 'ノッチに、集中タイマー。',
      body: 'ドラムを回して「Start」を押せば、作業中もカウントダウンはノッチに表示されたまま。時間になると、Vortexが音を鳴らし、気づくまでノッチを点滅させます。',
    },
    shelf: {
      ...en.features.shelf,
      title: 'ファイルの一時置き場。',
      body: 'ファイルはノッチにドロップしておき、あとでブラウザやチャット、アップロード画面へドラッグして渡せます。ビルドフォルダを指定しておけば、新しい.ipa、.apk、.aabは自動的にシェルフに並びます。',
    },
    clipboard: {
      ...en.features.clipboard,
      title: 'クリップボード履歴を、ノッチからすぐに。',
      body: 'テキスト、リンク、画像、ファイルを、1か月、または好きな期間だけ保存します。クリックすればもう一度コピーでき、検索ならスクリーンショットの中の文字も見つかります。パスワード管理アプリが機密扱いにしたコピーは、ディスクに保存されません。',
    },
    screentext: {
      ...en.features.screentext,
      title: '選択できない文字も、コピー。',
      body: 'チャットのスクリーンショット、動画のワンシーン、エラー表示。「Copy Text」を押して枠で囲めば、もうクリップボードの中です。QRコードなら、そのリンクやテキストをコピーします。読み取りはすべて、Apple VisionがMac上で行います。',
    },
    tasks: {
      ...en.features.tasks,
      title: '画面に映るものを、何でもタスクに。',
      body: 'ショートカットを押し、必要な部分を囲んで、Returnキーを押すだけ。Vortexは画像を、アプリ名、ウインドウのタイトル、ページのアドレスとともに保存します。写っている言葉なら、何でも検索で見つけられます。',
    },
    keys: {
      ...en.features.keys,
      title: 'Claude Codeは使えても、中身は見えないキー。',
      body: 'データベースのURL、APIトークン、パスワードは、キーチェーンに入ったまま。Claude Codeは値を入れる場所に{{name}}と書き、Vortexがコマンドを実行して、出力から値を取り除きます。セッションで初めてキーを使うときは、ノッチで許可します。',
    },
    keyboard: {
      ...en.features.keyboard,
      title: '掃除の間は、キーボードをロック。',
      body: 'ボタンひとつで、文字キー、Esc、ファンクションキー、明るさや音量のキーをロックします。マウスとトラックパッドは使えるままなので、クリックひとつで元に戻せます。Touch IDとCaps Lockだけは、macOSの制限でロックできません。',
    },
    home: {
      ...en.features.home,
      title: 'Homeを、自分の使いやすい配置に。',
      body: 'Homeはウィジェットを並べるグリッドで、ノッチの横にももうひとつ置けます。ウィジェットをドラッグすれば、ほかが場所を空けます。サイズを選び、使うものを追加して、不要なものは外せます。',
    },
    films: {
      open: 'ポインタがMacBookのノッチに移動すると、その下にVortexが開く。上にタイマー、下にクリップボードとシェルフ。',
      agents: 'Claudeの質問が3つの答えの付いたカードになってノッチから出て、クリックで1つを選ぶ。続いてClaudeがコマンドの実行を求め、「Allow」をクリックして許可する。',
      ukraine: 'ウクライナの地図に空襲警報の出ている地区が示され、続いて時間ごとの停電スケジュールが表示される。',
      timer: 'ポインタが5分のタイマーを開始し、Vortexが閉じると、残り時間がノッチの横でカウントダウンする。',
      shelf: 'デスクトップの画像をノッチまでドラッグすると、Vortexがシェルフを開く。そこで放すと、画像がタイルになって並ぶ。',
      clipboard: 'クリップボード履歴に並ぶテキスト、コマンド、スクリーンショット。「build」で検索すると、メモとスクリーンショットの中の文字が見つかる。',
      screentext: '静止した画面で、スクリーンショットのエラー表示を枠で囲むと、3行コピーしたことをノッチが知らせる。',
      tasks: 'チャットのメッセージを枠で囲むとタスクになり、「ipad」で検索すると見つかる。',
      keys: 'ノッチから「Use the key deploy-token?」というカードが出る。その下にはコマンドの全文。ポインタが「Allow」をクリックすると、カードが消える。',
      keyboard: 'すべてのキーがロックされている。実際のキーを拭くと画面のキーが明るくなり、クリックするとキーボードが元に戻る。',
      home: 'Homeのエディタで、クリップボードとシェルフの位置が入れ替わり、シェルフが小さくなる。',
    },
  },
  copyCommand: {
    copy: 'コピー',
    copied: 'コピーしました',
  },
  more: {
    title: 'あなたの働き方に合わせて。',
    titleQuiet: 'ノッチがあってもなくても、ショートカットでもスクリプトでも。',
    items: [
      {
        ...en.more.items[0],
        title: 'ノッチがなくても大丈夫。',
        text: 'ノッチのないMacや外部ディスプレイでは、Vortexはメニューバーのアイコンの下に開き、タイマーはアイコンの横に表示されます。',
      },
      {
        ...en.more.items[1],
        title: 'ショートカットは自由に。',
        text: 'Vortexを開く、好きなタブに移動する、タスクを作り始める。どれも自分で設定したショートカットで操作できます。初期状態では、ショートカットは何も割り当てられていません。',
      },
      {
        ...en.more.items[2],
        title: 'スクリプトからも。',
        text: '`open -a Vortex <files>`で、ウインドウを開かずにファイルをシェルフに置けます。',
      },
      {
        ...en.more.items[3],
        title: 'ひとつの用途に、ひとつの道具。',
        text: 'Homeのユーティリティのボタンの奥には、キーボードの掃除、Screen Text、そしてディスプレイを閉じてもMacをスリープさせないStay Awakeがあります。',
      },
      {
        ...en.more.items[4],
        title: 'ライトとダーク。',
        text: 'VortexはMacの外観モードに合わせるか、選んだモードのままにできます。',
      },
      {
        ...en.more.items[5],
        title: '英語とウクライナ語。',
        text: 'Vortexはこの2つの言語に対応しています。Macの言語に合わせるか、「Settings」で選んだ言語で表示します。',
      },
    ],
  },
  privacy: {
    title: 'インターネットなしでも動く。',
    titleQuiet: 'データは、お使いのMacにとどまる。',
    body: '主な機能は、インターネットなしで動きます。解析も、アップデートの確認も、アカウントもありません。Air Alertsのようにインターネットが必要な機能は、追加する前にそのことを示し、接続先はその機能のページで確認できます。',
    facts: [
      { label: 'データの保存先', text: en.privacy.facts[0].text },
      { label: '機密情報の保存先', text: 'ログインキーチェーン' },
      { label: '文字認識', text: 'お使いのMac上で実行' },
      { label: '2つの待ち受け', text: 'どちらもこのMac内だけ。Claude Code用のMCPサーバにはトークンが必要で、ノッチからClaude Codeに答えるAgents用のソケットファイルはお使いのアカウントだけが開ける' },
      { label: 'ルール', text: '上記の2つと1つのクライアント以外にネットワーク処理のコードがあると、ビルドチェックが失敗する' },
      { label: 'Claude Code', text: 'Vortexが`claude`を実行するのは、接続、その確認と解除、開いているチャットの一覧のためだけ' },
      { label: 'このサイト', text: 'Cookieなし、解析なし、サードパーティへのリクエストなし' },
    ],
    figure: {
      ...en.privacy.figure,
      label: '解析も、アップデートの確認も、アカウントもありません。Claude Codeは127.0.0.1でVortexにつながります。',
      mac: 'お使いのMac',
      internet: 'インターネット',
      blocked: ['解析', '更新確認', 'アカウント'],
    },
  },
  openSource: {
    ...en.openSource,
    title: '無料で、オープンソース。',
    titleQuiet: 'GPLv3。読んで、ビルドして、書き換えて。共有するものはオープンなまま。',
    body: (features: number) => `VortexはSwift 6とSwiftUIで書かれたネイティブのMacアプリで、The Composable Architectureをベースにしています。${features}個の機能はそれぞれモジュールになっていて、自分のタブ（ユーティリティならHomeのユーティリティにあるボタン）、ウィジェット、設定、データベースのテーブル、ドキュメントを持っています。ある機能のフォルダと、それを登録している数行を削除しても、残りはそのままビルドできます。`,
    note: (readme: string) => `Xcodeが必要です。ビルドし直しても許可を保つ方法は[README](${readme})で説明しています。`,
    code: 'GitHubでコードを読む',
    contribute: '開発に参加するには',
    figure: {
      ...en.openSource.figure,
      label: 'モジュールになったVortexの機能。1つずつ取り外しても、残りはビルドできます。',
    },
  },
  download: {
    ...en.download,
    title: 'VortexをMacに。',
    titleQuiet: '無料。Appleシリコン搭載のMac、macOS 14以降に対応。',
    button: (version: string) => `Vortex ${version}をダウンロード`,
    meta: (version: string) => `バージョン${version} · GitHub Releasesのzip · GPLv3ライセンス`,
    firstTitle: '初めて開くとき',
    steps: [
      'zipを展開してVortexを開くと、macOSに止められます。VortexはAppleの公証を受けておらず、公証には有料のデベロッパアカウントが必要なためです。「完了」をクリックします（macOS 14では「キャンセル」）。',
      '「システム設定」＞「プライバシーとセキュリティ」を開き、「セキュリティ」までスクロールして、Vortexに関するメッセージの横にある「このまま開く」をクリックします。macOS 14では代わりに、Controlキーを押しながらVortexをクリックし、「開く」を選ぶこともできます。',
      'Vortexが「アプリケーション」フォルダへの移動を提案し、続けてセットアップを案内します。',
    ],
    terminal: 'または、これらの手順なしでターミナルからインストール：',
    permissionsTitle: 'どの許可も任意',
    permissions: [
      { name: '通知', use: 'タイマーの終了、ウクライナの空襲警報と停電' },
      { name: 'アクセシビリティ', use: 'キーボードの掃除' },
      { name: '画面収録', use: '画面からのタスク作成とScreen Text' },
      { name: 'オートメーション（ブラウザごと）', use: 'タスクに記録するページのアドレス。初回にmacOSが確認します' },
      { name: 'ほかのアプリからペースト', use: 'クリップボード履歴。確認を求めるバージョンのmacOSのみ' },
    ],
    permissionsNote: '初回起動時に、Vortexが順を追って案内します。許可がオフになっている機能には黄色い警告が表示され、クリックすると許可をオンにできます。',
    phone: {
      note: 'VortexはMacで動作します。リンクを自分に送って、Macでダウンロードしてください。',
      share: 'Macに送る',
      copied: 'リンクをコピーしました',
      shareTitle: 'Vortex — MacBookのノッチを、仕事道具に',
    },
  },
  faq: {
    title: 'よくある質問。',
    titleQuiet: '率直な答え。',
    more: (issues: string) => `ほかに知りたいことがあれば、[GitHubで質問してください](${issues})。`,
    items: (contributing: string, widgets: string) => [
      {
        q: 'Vortexは無料ですか？',
        a: 'はい。VortexはGPLv3ライセンスの無料のオープンソースソフトウェアです。サブスクリプションもアカウントも必要ありません。',
      },
      {
        q: 'MacBook NeoなどノッチのないMacでも使えますか？',
        a: 'はい。ノッチのないMacや外部ディスプレイでは、Vortexはメニューバーのアイコンの下に開き、タイマーなどの表示はアイコンの横に出ます。',
      },
      {
        q: 'VortexはどのMacで動きますか？',
        a: 'Appleシリコン（M1以降）を搭載し、macOS 14 Sonoma以降を実行しているMacで動作します。Intelプロセッサ搭載のMacには対応していません。',
      },
      {
        q: 'Vortexはデータを収集しますか？',
        a: 'いいえ。解析も、アップデートの確認も、アカウントもありません。データは`~/Library/Application Support/Vortex`に、機密情報はログインキーチェーンに保存されます。',
      },
      {
        q: '使わない機能はオフにできますか？',
        a: 'はい。セットアップ中に使う機能を選べます。おすすめの機能には最初からチェックが入っています。あとからサイドバーのパズルのピース「Features」で、どの機能も追加・削除できます。追加していない機能は動作せず、Vortexがその機能のために許可を求めることもありません。削除した機能のデータは、その機能のページの「Erase Data…」で消去するまで残ります。',
      },
      {
        q: 'macOSでVortexが開けないのはなぜですか？',
        a: 'VortexがAppleの公証を受けていないためです。公証には有料のデベロッパアカウントが必要です。「システム設定」＞「プライバシーとセキュリティ」を開き、Vortexに関するメッセージの横にある「このまま開く」をクリックしてください。macOS 14では、「アプリケーション」フォルダでControlキーを押しながらVortexをクリックし、「開く」を選ぶこともできます。',
      },
      {
        q: 'Claude Codeはどうやってキーを見ずに使うのですか？',
        a: 'Vortexでキーに名前を付けます。Claude Codeは値を入れる場所に`{{name}}`と書き、ローカルのMCPサーバを通じてコマンドをVortexに送ります。Vortexはキーチェーンの値を使ってお使いのシェルでコマンドを実行し、出力からその値を取り除きます。そのため、Claudeに届くのは結果だけで、キーは届きません。',
      },
      {
        q: '本番環境のキーをVortexに入れても大丈夫ですか？',
        a: 'それはあなたの判断次第です。値がClaudeに届くことはなく、キーを使うにはセッションごとに1回あなたの許可が必要です。ただし、コマンドが返す内容はClaudeに見えますし、意図的にエンコードされた値は出力の中で検出されません。また、コマンドの実行中は、Mac上のほかのプログラムからその値が見えます。',
      },
      {
        q: 'NotchNookやBoring NotchなどのDynamic Island風アプリとは何が違いますか？',
        a: 'Vortexは仕事のために作られています。ノッチから返せるClaude Codeへの答え、Claude Codeが値を見ないまま使えるキー、ビルドやファイルの置き場、画面から作るタスク、画面の文字のコピー、タイマー、クリップボード履歴を備えています。GPLv3ライセンスのオープンソースです。音楽の操作やカレンダーの機能はありません。[3つのアプリの比較](../notchnook-alternative/)（英語）もご覧ください。',
      },
      {
        q: 'Vortexをアップデートするには？',
        a: 'ターミナルのコマンドをもう一度実行するか、新しいバージョンをダウンロードして開きます。Vortexが「アプリケーション」フォルダの古いバージョンと入れ替わります。どのリリースも同じ証明書で署名されているため、許可はそのまま残ります。キーチェーンだけは、キーごとに一度だけ確認されます。「Settings」＞「General」の「Check for Updates」で最新のリリースを開けます。',
      },
      {
        q: '自分で機能やHomeのウィジェットを追加できますか？',
        a: `はい。\`Features/_Template\`（ユーティリティなら\`Features/_UtilityTemplate\`）をコピーして名前を変え、パッケージとレジストリに登録します。ひとつの機能は、Home用のウィジェットを2つまで持てます。手順は[CONTRIBUTING.md](${contributing})で、ウィジェットの作り方は[ウィジェットのガイド](${widgets})で説明しています。`,
      },
    ],
  },
  footer: {
    ...en.footer,
    tagline: 'Vortex — MacBookのノッチを、仕事道具に。',
    nav: 'プロジェクト',
    releases: 'リリース',
    contributing: '開発への参加',
    license: 'GPLv3ライセンス',
    tracking: 'このサイトも、あなたを追跡しません。Cookieも解析も使っていません。',
    languages: '言語',
  },
  guides: {
    title: 'ガイド',
    read: 'ガイドを読む：',
    inEnglish: '（英語）',
    inUkrainian: '（ウクライナ語）',
    breadcrumb: 'パンくずリスト',
    contents: 'このページの内容',
    updated: (date: string) => `${date}更新`,
    questions: 'よくある質問',
    film: '動画で見る',
  },
};
