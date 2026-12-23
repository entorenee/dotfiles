# The `agenix` CLI reads this; the flake never evaluates it. The CLI looks for
# ./secrets.nix in the working directory, so run `agenix -e` from inside here.
#
# Do not add a Yubikey here: age speaks neither GPG nor ssh-agent, so every
# recipient has to be a machine identity. See CONVENTIONS.md, "Secrets".
#
# breakGlass belongs on every entry below: `agenix -r` decrypts *every* file
# listed here and aborts on the first it cannot read, so an entry that omits it
# can never gain a recipient afterwards.
let
  # Offline, generated on airgap. Private half: KeePassXC + offline media.
  breakGlass = "age13ljclxmzkrvnyynzuzwf8dy4tggneedpet4xtlzz07p3se340d6s2r8l6q";

  # hub's sshd host key, pasted verbatim. The trailing `root@nixos` is sshd's
  # default label; age matches on key material alone, so don't tidy it to `hub`.
  hubHost = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGd15a4vpLYCxY7gNHflAiuYmZVyxQvM8iM3L+jGw4Md root@nixos";

  # The desktops' hand-placed identities at ~/.config/age/keys.txt. Each machine
  # is on its own secret's recipient list, so unlike hub's keys these stay
  # re-editable from the machine that owns them.
  hesterUser = "age147etejh9d4ymfs26pfasz2j2f454fn2u8whmzuygwg47938mxfnqhpg8ke";
  fwUser = "age12qnppa5s2gdut38lakharaq3vufpr57j3y0ud567c58wwnva952qtld9m4";
  lyraUser = "age1s54j9zy0ps97vhzxtu5m5rl9w5gxrwjlfeayx7wk2qs0hg3fa3wsawl994";
  # alice-liddell's is post-quantum (`age-keygen -pq`, age >= 1.3). age 1.4
  # encrypts a file to it alongside the classic keys, but that file is then
  # only as strong as its weakest recipient.
  aliceUser = "age1pq1xrfnxawqppe092gskq2pc09rxfezy26xtwekkf6f2eq8u43x3tuvagj6th34z8s8ejtklsfm3ks964z3ywr59zj4xzvntxzsr8fhtk6pkqmmq7k53p5v3prsu9fhrhlttmyfnjytqj0p06pxqzd59e7s0yrhjwu9q507pxazap5kapy8h5hx3ndeg4warf3gxwujdacc4v8lh250kd327jemwf5s0asjtyu33dgqx2v7342kk4gvzjgywempqj57j3jlfjmeumdj6wpp4mgh3qxzhger073gnnzfdcd249hfxz2nfftqd0pn7xdrksznd80hws3gnd7m8en0r03h4w6xv3mxcex8c7tamjncs3p6nr53g0f8t0mu5gf85zdew0kgd9m8w5ktgcdhwwttleua3smzk95u28ayt2rx5q83hydtxmptumetd05m98vdgyptvge6scg67n98k6ffp9yv8rqlwq3c8vzvs0rq0j74nfss5dgnvz3vgj5y7a5utcae2cvqjynug6ersv3v5fevcazjrx0m7743z7awd2eqfag3vm7kw2cr79xq3q28jefj23wydkkvdghtg6wz82dxxn4sadzs9uwxk0dtu7j76gpk3vny4t42rjytv05khfg54dyy2fvk7ztxscyavrv25gd0859t9j7xmdm8g59ws05dszr72qmev4ggak2jthtcz60qya0y8ax2kcncfwj9jy2vewz7mf8a6culxfn3ca5rdmz440d7vz4k25t357u9vzzsd6ydvtyjv45l2vc3fv5mt2mxpayf9nw8ga3pvwrwqz9cmnsrht35fxaja88cy3dalqvgdm5k4kx6c9qvfs3d73d7r7nsqu290ljnezwj8s2pu4nh7aj57xy4wl6jk6p27dyz6r9mec9gnnpv3h9mzxq6e38qhcgx6vj88gwnftuycjqmlv9pe7tvrxt35rnk3wfk2w3js49ppqupa34jjxcrecx0255r6vmf8vvt3efm987kqzwnzk4lmzw4hqn3hajq48u6hqpzy2f70p979tpgw4muskgvdqcdz9kc0z9m2auhrdpqkhkpw6uh8ynjcced9pjweky9npfqz22tqc3aznp6e6ujw3ds85yxjsl7k62pepmwjvue293zwu0evjfeexk4x3l02wmuun4r5s5js0wpz6hz8wfp79fwqw58ry44gdmz2j54ezat34fzhstv4q7cnlnak39lwet7u2zaqhg4hnlh2qzlppg032f8kuy9z9vvstcv8hn5p88nv5ty69gvt2suz7mzd4mlvh6cw3390a6suauyrssj8n7utt3pj4a57zddjusplmq4xekn092gaw7ac9v9rluql9dkd2ntgxvdxg2np7qkxxfmnnlrv226vhl8kq4g6jzzylpkedqmn3km2e9l2c5u033qwsgmwy5xkm5u5fug2wg8l2dq9lmmumate7edw5qyr263dvspnggzcd0n2u5e0w9uaw77gvqluj4kszwhtgfmppe97xgzg9ee40v36rq2s7lt0z265k4hwyvt4qgm9adk4uf4ge6yggzkjz9htdxt0j33cffkc4jswely6u3hnjjqzgf8vladg2tc7e9caryczvfs3q4egff8yzmwsupt4lrtazv2z2hsj20u5tml6jqn8qzwn66rxtjp4jnuhydqgecuhnpvgj5ty3eqxpp7cz279xcur4n7j5njv89ujyj832v465whlk4p98rnxs7gtx22ctzgvy2k6z3pdmvc29f3wp3hnsxpg6e7n2qpg8fskmf6g036qwllwzd4dzpnrqazy4m4xm4ck3amfy8hw5alttagg6gkyjs90du5rxcm90ykuzcswmmmyfh58nu27nuxgyx6adv2c3wczg9fxe7zy28sv4yfut0h2t4m6cllenhjfc9002thrv0h4eey";
in {
  "friction-deploy-hub.age".publicKeys = [breakGlass hubHost];
  "dotfiles-deploy-hub.age".publicKeys = [breakGlass hubHost];

  # One write key per machine, so revoking a machine at GitHub revokes exactly
  # that machine.
  "friction-deploy-hester-prynne.age".publicKeys = [breakGlass hesterUser];
  "friction-deploy-fw-skyler.age".publicKeys = [breakGlass fwUser];
  "friction-deploy-lyra-silvertongue.age".publicKeys = [breakGlass lyraUser];

  # beets runs only on hester-prynne (its homeImports).
  "beets-listenbrainz.age".publicKeys = [breakGlass hesterUser];
  # MusicBrainz username + Applications-page token for beets' mbcollection.
  "beets-musicbrainz.age".publicKeys = [breakGlass hesterUser];
  # Discogs personal access token for discogs-notes (Settings → Developers).
  "discogs-token.age".publicKeys = [breakGlass hesterUser];

  # Access Home Server MPD instance
  "mpd-password.age".publicKeys = [breakGlass fwUser hesterUser aliceUser];
}
