///|
fn bullet_metrics_result(anchor : String, bullet : String, leading : Bool, spacing : String, terminal : String, kind : String) -> PptxResult raise {
  let paragraph = "<a:p><a:pPr>" + spacing + bullet + "</a:pPr>" +
    (if leading { "<a:br/>" } else { "" }) +
    "<a:r><a:rPr sz=\"1000\"/><a:t>Body</a:t></a:r><a:endParaRPr sz=\"" + terminal + "\"/></a:p>"
  trailing_layout_result(anchor,paragraph,kind~)
}

///|
let bullet_metrics_small = "<a:buSzPts val=\"500\"/><a:buChar char=\"•\"/>"

///|
let bullet_metrics_large = "<a:buSzPts val=\"4000\"/><a:buChar char=\"•\"/>"

///|
test "PPTX first line includes large text bullet metrics" {
  for anchor in ["t","ctr","b"] {
    for kind in ["","title","ctrTitle"] {
      let small = bullet_metrics_result(anchor,bullet_metrics_small,false,"","1000",kind)
      let large = bullet_metrics_result(anchor,bullet_metrics_large,false,"","1000",kind)
      let expected = match anchor { "ctr" => 9.75; "b" => -7.5; _ => 27.0 }
      for text in ["Body","•"] {
        assert_true((trailing_layout_y(large,text)-trailing_layout_y(small,text)-expected).abs()<0.0001,msg=anchor+kind+text)
      }
    }
  }
}

///|
test "PPTX first empty line retains max bullet and terminal metrics" {
  for anchor in ["t","ctr","b"] {
    let small = bullet_metrics_result(anchor,bullet_metrics_small,true,"","1000","")
    let large = bullet_metrics_result(anchor,bullet_metrics_large,true,"","1000","")
    let expected = match anchor { "ctr" => 17.25; "b" => 0.0; _ => 34.5 }
    assert_true((trailing_layout_y(large,"Body")-trailing_layout_y(small,"Body")-expected).abs()<0.0001)
    let terminal_small = bullet_metrics_result(anchor,bullet_metrics_small,true,"","6000","")
    let terminal_large = bullet_metrics_result(anchor,bullet_metrics_large,true,"","6000","")
    assert_true((trailing_layout_y(terminal_small,"Body")-trailing_layout_y(terminal_large,"Body")).abs()<0.0001)
  }
}

///|
test "PPTX bullet points percent and line spacing preserve natural metrics contracts" {
  let points=bullet_metrics_result("t",bullet_metrics_large,false,"","1000","")
  let pct=bullet_metrics_result("t","<a:buSzPct val=\"400000\"/><a:buChar char=\"•\"/>",false,"","1000","")
  assert_eq(points.bdf,pct.bdf)
  for (spacing,expected) in [("<a:lnSpc><a:spcPts val=\"2000\"/></a:lnSpc>",-7.5),("<a:lnSpc><a:spcPct val=\"150000\"/></a:lnSpc>",44.25)] {
    let small=bullet_metrics_result("t",bullet_metrics_small,false,spacing,"1000","")
    let large=bullet_metrics_result("t",bullet_metrics_large,false,spacing,"1000","")
    assert_true((trailing_layout_y(large,"Body")-trailing_layout_y(small,"Body")-expected).abs()<0.0001)
  }
}

///|
test "PPTX bullet metrics affect only first line and keep image bullet excluded" {
  let body : PptxStyledChar = {
    text:"A",family:"sans-serif",weight:400,style:0,size:10,color:0x000000ffU,
    advance:5.5,space:false,cjk:false,break_after:false,hard_break:false,no_break:false,
    face:"",choice:None,record_family:"sans-serif",record_weight:400,record_style:0,asc:9,desc:2.5,
  }
  let br = {..body,text:"",advance:0,hard_break:true,asc:0,desc:0}
  let fonts = pptx_font_context(@canvas.Fonts::new(None),Map([]))
  let props = pptx_paragraph_props([])
  let layout = pptx_layout_paragraph([body,br,body],props,"•",40,"sans-serif",400,0,0x000000ffU,"",200,fonts)
  assert_eq((layout.lines[0].asc,layout.lines[0].desc,layout.lines[0].height),(36.0,10.0,46.0))
  assert_eq((layout.lines[1].asc,layout.lines[1].desc,layout.lines[1].height),(9.0,2.5,11.5))
  let empty = pptx_layout_paragraph([br,body],props,"•",40,"sans-serif",400,0,0x000000ffU,"",200,fonts,terminal_asc=54,terminal_desc=15)
  assert_eq((empty.lines[0].asc,empty.lines[0].desc,empty.lines[0].height),(54.0,15.0,69.0))
  let image = pptx_layout_paragraph([body],props,"•",40,"sans-serif",400,0,0x000000ffU,"image",200,fonts)
  assert_eq((image.lines[0].asc,image.lines[0].desc,image.lines[0].height),(9.0,2.5,11.5))
  for (bullet,size) in [("",40.0),("•",5.0),("•",10.0)] {
    let control = pptx_layout_paragraph([body],props,bullet,size,"sans-serif",400,0,0x000000ffU,"",200,fonts)
    assert_eq((control.lines[0].asc,control.lines[0].desc,control.lines[0].height),(9.0,2.5,11.5))
  }
}
