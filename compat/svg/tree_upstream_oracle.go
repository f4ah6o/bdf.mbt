// Run from the fixed shibukawa/bdf checkout; see compare_tree_upstream.py.
package main

import (
 "encoding/json"
 "fmt"
 "os"
 "github.com/shibukawa/bdf/image/svg"
)

type row struct { Name string `json:"name"`; Attrs map[string]string `json:"attrs"`; Children []int `json:"children"`; Parent *int `json:"parent"`; Text string `json:"text"` }
type tree struct { Nodes []row `json:"nodes"`; IDs map[string]int `json:"ids"`; Warnings int `json:"warning_count"` }
func serialize(d *svg.Document) tree {
 r:=tree{Nodes:[]row{},IDs:map[string]int{},Warnings:len(d.Warnings)}
 indices:=map[*svg.Node]int{}
 var visit func(*svg.Node,*int) int
 visit=func(n *svg.Node,p *int) int {
  i:=len(r.Nodes); indices[n]=i; attrs:=map[string]string{};for k,v:=range n.Attr {attrs[k]=v}
  r.Nodes=append(r.Nodes,row{Name:n.Name,Attrs:attrs,Children:[]int{},Parent:p,Text:n.Text})
  for _,c:=range n.Children {idx:=i; child:=visit(c,&idx);r.Nodes[i].Children=append(r.Nodes[i].Children,child)}
  return i
 }
 visit(d.Root,nil);for k,n:=range d.IDs {r.IDs[k]=indices[n]};return r
}
func main() {
 cases:=[]struct{name,source string;depth,limit int}{
 {"empty", `<svg/>`,256,100},
 {"basic", `<svg width="10"><g><rect id="x"/><circle id="x"/></g></svg>`,256,100},
 {"namespaces", `<s:svg xmlns:s="urn:s" xmlns:x="urn:x" s:height="20"><s:use x:href="#old" href="#new"/><s:use href="#new" x:href="#old"/></s:svg>`,256,100},
 {"text", `<svg><g>ignored<text>A&amp;B<![CDATA[<C>]]>D<tspan>two</tspan>end</text><a>link</a><title>ignored</title></g></svg>`,256,100},
 {"whitespace", `<svg>outside<text> a  b </text><textPath>x</textPath></svg>`,256,100},
 {"depth", `<svg><g><rect/></g><circle/></svg>`,2,100},
 {"nodes", `<svg><g/><rect/><circle/></svg>`,256,2},
 {"style", `<svg><style>rect { fill: red }</style><rect id="r"/></svg>`,256,100},
 {"nonstandard-namespace", `<svg xmlns="urn:other"><g/></svg>`,256,100},
 {"empty-id", `<svg><g id=""/><g id="a"/><g id="a"/></svg>`,256,100},
 {"xml-decl-utf8", `<?xml version="1.0" encoding="UTF-8"?><svg><rect/></svg>`,256,100},
 }
 out:=map[string]tree{};for _,c:=range cases {d,e:=svg.Parse([]byte(c.source),&svg.Options{MaxDepth:c.depth,MaxNodes:c.limit});if e!=nil{fmt.Fprintln(os.Stderr,c.name,e);os.Exit(1)};out[c.name]=serialize(d)}
 b,e:=json.Marshal(out);if e!=nil{panic(e)};fmt.Println(string(b))
}
