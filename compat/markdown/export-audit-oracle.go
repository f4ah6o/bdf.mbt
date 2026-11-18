//go:build ignore

// Run using the fixed upstream module, never the candidate implementation.
package main

import (
 "bytes"
 "encoding/json"
 "fmt"
 "os"
 "sort"
 "github.com/shibukawa/bdf"
 "github.com/shibukawa/bdf/text/markdownbdf"
)

type file struct { Name string `json:"name"`; Bytes []byte `json:"bytes"` }
func run(path, profile string) map[string]any {
 r,err:=bdf.OpenSingleFile(path); if err!=nil{return map[string]any{"ok":false,"stage":"open","error":err.Error()}}
 defer r.Close()
 doc,err:=r.ToDocument(); if err!=nil{return map[string]any{"ok":false,"stage":"read","error":err.Error()}}
 files:=[]file{}
 sink:=func(name string,data []byte)(string,error){files=append(files,file{name,append([]byte{},data...)});return name,nil}
 imageSink:=func(name string,data []byte)(string,error){return sink("images/"+name,data)}
 opts:=&markdownbdf.Options{Image:imageSink, File:sink, KeepRunning:profile=="keep-running",InternalLinks:profile=="internal-links"}
 if profile=="images-none"{opts.Image=nil}
 if profile=="tables-files"{opts.Tables="files"};if profile=="tables-none"{opts.Tables="none"}
 var text bytes.Buffer
 result,err:=markdownbdf.Write(&text,doc,opts)
 if err!=nil{return map[string]any{"ok":false,"stage":"export","error":err.Error()}}
 sort.Slice(files,func(i,j int)bool{return files[i].Name<files[j].Name})
 warnings:=result.Warnings;if warnings==nil{warnings=[]string{}}
 return map[string]any{"ok":true,"markdown":text.String(),"files":files,"warnings":warnings,"views":result.Views,"images":result.Images,"tables":result.Tables}
}
func main(){
 if len(os.Args)!=3{fmt.Fprintln(os.Stderr,"usage: oracle INPUT.bdf PROFILE");os.Exit(2)}
 p:=os.Args[2];switch p{case "default","keep-running","internal-links","images-none","tables-files","tables-none":default:fmt.Fprintln(os.Stderr,"unknown profile");os.Exit(2)}
 if err:=json.NewEncoder(os.Stdout).Encode(run(os.Args[1],p));err!=nil{panic(err)}
}
