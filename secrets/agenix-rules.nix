# Auto-generated from README.org
let
  dae = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJb9ab/4suVTwap6zlA2TMv0hfnBJ7WZ94a2lBcKN2Fd agenix_dae";
  vps = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILfaH5g1VWv5zZmWJRXQtoxLiy0XJYQF2bIMRQLfzyBW";
in
{
  "config.mihomo.yaml.age".publicKeys = [
    "age1pq1xkdxyl44n3rm523ggk7fnu6fknszut4uzaewqutatq3t8rzlzad4wkxpxmpq3zc5s24jjxdy0r58enyywe4qwwjhh20yvzaqhr53at26eaqsc9u7qdzntqm76tzy78022072vawvzz6szdfsh3g9wwf5ekt957wr3d39fas7ajancwhz9qrm2t626408d65h5zamwt2v8xttkvesy2xcm6dvgn3xny6r57dcyyyrtvswmact3me3mqxys35tdy6gqzjw8fw8z6zprgjp04zz4fytwpmsm6grs53q8u2e80zmjvy2s2pgnv5ddur8ynmntr8tyskmtqtaj95jrjrny6yxvngawv3wuptxtty39fq886g6x0tv5mplcce0tjpqflkgdlh8nmffrgy2qdqj7tzhjkn4vt8mnlefkvw2hqdmadf4wf489hd5waegx4pq7ugy9gd7hhvnqke2nhdvt2zy65vlcwsdua6zafv6gjcwgasu6e9deeudp4jhjzqx5kyxs4hqn9cau2myqxs40g6uxv7mtp48vel5wjtextkggfcuyxc8hw4f2vv96knjctyj20s59m5lhtdj7z203x2k9zk9k55g9q4evz84skxkjufk88u69h864pz6xvgssaaed7xdwej5ev3m2u689g7j2euw3z4kzlz4d4rkwkz74ryglxj96y5z9g6zwjg4x9xn8ss5zgte9p4h95pntq0skf0zrwsl6mpsg65veryxpnkfweavc629drxd7a7x8qrfq9cjgf4ky5yxtxxfav5xwaexzjwc8xkhwk4mvpqchfpz02z4nhzt8209xntvsmxvtawgxc7rft0gkpqk2ul87sn2fqcap6fnsdf23uzaytzjcjckxadnuwnn35u595nvfplczux5dm98j06sfmjjx007yp3xzpvk569hrg7gj3xvx4yjq6rsevku08rsy8jeeytq4f6lw0568zwmhzyysknhec3hr0e8sse0uvd0hjvhlezqqlnntkvcqcygxzqxraexqddmfm0j8qa5c3cs3f53x9wq9t980jxeqqy2jy9ksef77dcg98tc0u4sv95fkgjstze9rq545u2syw6u38vrg42s8v06rzuqeve8vyqqp02s3gltsdfx5z42wrms5q8kqc8vkejtfv64z29ve95xtdt80l3n8t8r276e08p8nlmq7ngk0tdlg8ul7u492ev2p3j4u7s3z6a7ya5dh2n0tvtz9y69pfznpq8j26jtfdwmrdpr33apvsktrxxges72c5r956mqyzt85zjv04e3kjkc4xwazzs6ycqnjwvrwp9kjy8qzasx72297zrrpz4utpvf43dwp2nrpqgeykpqdvakxctuzldxkc2nujm09syvp39udl2evhuff2cdzepk46txdjwqd4r4k8hwk4qqx26zv8dx6qtmx30npv7ccavkws33sv3nuykg3cvq54stughl8attuf3z4fuq9nm0klgfp9zx24jnflnejnrzrkgecy2tx46rvdvphemphaw3q0cq4tg35g8gnsj3merjsd7kgukyztn5ceyz7kgpn5ucgf3c36w5sceczxcl852l9eygfztfkrzj4qxqw9n9geaukd6flqt3dmce8yx2suv2z6ep44qherj9ycnlpvwxhj9su9s3fcezgvcr9exp2ese78qf6vz8d6gzyf2zyy4yqg8ezxs8dcqr6h2qgx25r79l9jhmrgjrsf98qxur8c6xs3lh0fytx4nrjua8xgyg29ds0gyt92dnaf5z0p20w2y2m7k48uwjdpyw8flfc4wrpeuk66zr5f89kxxy8grpv48yzzhkhjtzr2jz033rljnryurpsv5358g4j9xxl0xmjl3wwv2lzffmauewfq03mqvw3hvacev39rg45pf623kt8ym9tnjatgx4fg7amg07"
  ];
}
// builtins.listToAttrs (
  map
    (name: {
      name = "vps/${name}";
      value.publicKeys = [
        dae
        vps
      ];
    })
    [
      "root-password.age"
      "qq-config.toml.age"
      "qq-secrets.env.age"
      "qq-management.env.age"
      "qq-model-tunnel.env.age"
      "qq-napcat.env.age"
      "web-outfit-studio-caddyfile.age"
      "web-qq-agent-public-caddyfile.age"
      "web-qq-agent-public-env.age"
      "web-cloud-agent-config.age"
    ]
)
