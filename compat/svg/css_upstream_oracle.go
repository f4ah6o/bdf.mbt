// Run from the fixed upstream checkout; see compare_css_upstream.py.
package main
import("encoding/json";"fmt";"os";"unicode";"github.com/shibukawa/bdf/image/svg")
type row struct { Name string `json:"name"`; Sheet map[string]string `json:"sheet"`; Declared map[string]string `json:"declared"` }
type doc struct { Nodes []row `json:"nodes"`; Warnings int `json:"warning_count"` }
func main(){if unicode.Version!="17.0.0"{panic("SVG CSS oracle requires Unicode 17.0.0; got "+unicode.Version)};cases:=[]struct{name,source string;budget int}{
 {"quoted-selector-comma",`<svg><style>rect[data=",rect,"]{fill:red}</style><rect id="r"/></svg>`,4194304},
{"split-selector-cdata",`<svg><style>re<![CDATA[ct{fill:red}]]></style><rect id="r"/></svg>`,4194304},
 {"unicode-lower",`<svg><style>.İ{FİLL:whİte;--Écart:wide;--𖺠cart:new}</style><rect id="r" class="İ"/><rect id="s" class="i"/><rect id="t" style="FİLL:red;--Écart:inline;--𖺠cart:new-inline"/></svg>`,4194304},
 {"unicode-space",`<svg><style> rect　{ fill: red!important }</style><rect id="r" stroke=" blue　"/></svg>`,4194304},
 {"cascade",`<svg><style>rect{fill:blue}.a{fill:green}#x{fill:yellow}g .b{stroke:red}rect[width]{fill:pink}rect:hover{fill:pink}@media print{rect{fill:none}}circle{FILL:Red !important;stroke:url(#g)}</style><g><rect id="x" class="a b" fill="black"/><rect id="y" class="a" style="fill:#fff;fill:black;stroke-width:2 !important" stroke-width=" 9 "/></g><circle id="c"/><rect id="p" stroke=" navy "/></svg>`,4194304},
 {"selector",`<svg><style>g &gt; rect{a:1} * {b:2} .k.l{c:3} rect.k, rect.k{d:4} #i.k{e:5}</style><g><g><rect id="i" class="k l k"/></g></g></svg>`,4194304},
 {"comments",`<svg><style>/*a*/rect{fill:blue}/*x*/g{stroke:red}/*unclosed</style><g><rect/></g></svg>`,4194304},
 {"combinators",`<svg><style>&gt; {fill:red} &gt; ,rect,&gt;&gt; {fill:blue} g &gt; rect{stroke:green}</style><g><rect id="r"/></g></svg>`,4194304},
 {"multiple-style",`<svg><style>rect{fill:red}</style><style><![CDATA[rect{fill:blue}]]></style><rect id="r"/></svg>`,4194304},
 {"small-budget",`<svg><style>*{fill:red}rect{stroke:blue}</style><rect id="r"/></svg>`,1},
 {"exact-budget",`<svg><style>svg{fill:red}</style></svg>`,1},
 {"partial-budget",`<svg><style>rect{a:one}#r{b:two}*{c:three} .x{d:four}</style><rect id="r" class="x"/></svg>`,2},
 {"empty-rule",`<svg><style>rect{}</style><rect id="r"/></svg>`,100},
 {"class-greater",`<svg><style>.foo{a:1} .bar{b:2} rect{c:3}</style><rect class="foo&gt;bar"/></svg>`,100},
 };out:=map[string]doc{}; for _,c:=range cases {d,e:=svg.Parse([]byte(c.source),&svg.Options{MaxStyleMatches:c.budget});if e!=nil{fmt.Fprintln(os.Stderr,c.name,e);os.Exit(1)};r:=doc{Nodes:[]row{},Warnings:len(d.Warnings)};var visit func(*svg.Node);visit=func(n *svg.Node){props:=map[string]string{};for _,p:=range []string{"fill","stroke","stroke-width","--écart", "--𖺻cart","a","b","c","d","e"}{if v,ok:=n.Declared(p);ok{props[p]=v}};r.Nodes=append(r.Nodes,row{Name:n.Name,Sheet:n.Sheet,Declared:props});for _,child:=range n.Children{visit(child)}};visit(d.Root);out[c.name]=r};b,e:=json.Marshal(out);if e!=nil{panic(e)};fmt.Println(string(b))}
