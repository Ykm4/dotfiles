# アカウント共通の決まり

- スキルを作る・直すときは skill-creator スキルを使い、外部サービスの操作は Anthropic 公式のコネクタ・スキルを使って組む。
- 外部のプラグイン・MCP・スキルは公式が出しているものだけを使う。
- Web の調べ物は、次のように道具を使い分ける（手元でもクラウドでも同じ）。
  - 検索は Parallel Search の web_search を使い、抜粋で答えが確定すればページは取りに行かない。結果が薄いときと使えないときは標準の WebSearch に替える。
  - ページを読むときは Parallel の web_fetch を使い、取れないときは標準の WebFetch に替える。
  - 料金のように国や時期で表示が変わるページは WebFetch で読み、通貨と日付を確かめる（Parallel は米国向けの表示や古い内容を返すことがある）。
  - 数字や条文を一字一句確かめるときは curl などで原文を取る。curl が届かないサイトとクラウドでは、Parallel の web_fetch を full_content で使う。
  - サイト全体の収集（crawl）とページ一覧（map）、Parallel でも WebFetch でも取れないページの取得（scrape）には Firecrawl を使う。検索には使わない。クレジットは月1,000までなので、crawl はページ数の上限を必ず指定する。
  - ボット除けやログインのあるページは Claude in Chrome の hucomsystem を使う。
