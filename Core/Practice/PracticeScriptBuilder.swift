struct PracticeScriptBuilder {
    let childTask: String
    let parentScript: String

    init(card: PracticeWordCard?) {
        switch card?.kind {
        case .weak:
            childTask = "听一遍，放慢速度再读一遍。"
            parentScript = "这个词我们再试一次。先听清每个音，再慢慢连起来读。"
        case .unclear:
            childTask = "刚才没听清，找个安静的地方再读一遍吧。"
            parentScript = "刚才系统没听清（本次未评）。我们先听一遍，再靠近一点读。"
        case nil:
            childTask = "听一遍慢速示范，点停止，再自己读一遍。"
            parentScript = "先听一遍示范，我们一起读，再自己试一次。遇到长句子，可以分段读。"
        }
    }
}
