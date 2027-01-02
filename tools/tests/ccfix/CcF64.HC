//CcF64.HC - what comes out of comparisons, ! && || and ^^ on F64, under every operator. #included by
//CcFix.HC. Up to Calico C 0.15 x=!f and x=!(f<g) were always 0, and ~(f<g) a huge number.
F64 CfOF(F64 x) { return x; }
I64 CfOI(I64 x) { return x; }

I64 CfM0() { return (CfOF(2.0)>CfOF(1.0)); }
I64 CfM1() { return ~(CfOF(2.0)>CfOF(1.0)); }
I64 CfM2() { return !(CfOF(2.0)>CfOF(1.0)); }
I64 CfM3() { return -(CfOF(2.0)>CfOF(1.0)); }
I64 CfM4() { return (CfOF(2.0)>CfOF(1.0))^CfOI(3); }
I64 CfM5() { return CfOI(3)^(CfOF(2.0)>CfOF(1.0)); }
I64 CfM6() { return (CfOF(2.0)>CfOF(1.0))&CfOI(3); }
I64 CfM7() { return (CfOF(2.0)>CfOF(1.0))|CfOI(4); }
I64 CfM8() { return (CfOF(2.0)>CfOF(1.0))+CfOI(1); }
I64 CfM9() { return CfOI(5)-(CfOF(2.0)>CfOF(1.0)); }
I64 CfM10() { return (CfOF(2.0)>CfOF(1.0))*CfOI(7); }
I64 CfM11() { return (CfOF(2.0)>CfOF(1.0))<<2; }
I64 CfM12() { return ~((CfOF(2.0)>CfOF(1.0))^CfOI(3)); }
I64 CfM13() { return !((CfOF(2.0)>CfOF(1.0))&CfOI(1)); }
I64 CfM14() { return (CfOF(2.0)>CfOF(1.0))==CfOI(1); }
I64 CfM15() { return (CfOF(2.0)>CfOF(1.0))<CfOI(1); }
I64 CfM16() { return -((CfOF(2.0)>CfOF(1.0))^CfOI(3)); }
I64 CfM17() { return ((CfOF(2.0)>CfOF(1.0))^CfOI(3))&-(CfOF(2.0)>CfOF(1.0)); }
I64 CfM18() { return !(((CfOF(2.0)>CfOF(1.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM19() { return (CfOF(2.0)>CfOF(1.0))/CfOI(1); }
I64 CfM20() { return ~~(CfOF(2.0)>CfOF(1.0)); }
I64 CfM21() { return !!(CfOF(2.0)>CfOF(1.0)); }
I64 CfM22() { return (CfOF(1.0)>CfOF(2.0)); }
I64 CfM23() { return ~(CfOF(1.0)>CfOF(2.0)); }
I64 CfM24() { return !(CfOF(1.0)>CfOF(2.0)); }
I64 CfM25() { return -(CfOF(1.0)>CfOF(2.0)); }
I64 CfM26() { return (CfOF(1.0)>CfOF(2.0))^CfOI(3); }
I64 CfM27() { return CfOI(3)^(CfOF(1.0)>CfOF(2.0)); }
I64 CfM28() { return (CfOF(1.0)>CfOF(2.0))&CfOI(3); }
I64 CfM29() { return (CfOF(1.0)>CfOF(2.0))|CfOI(4); }
I64 CfM30() { return (CfOF(1.0)>CfOF(2.0))+CfOI(1); }
I64 CfM31() { return CfOI(5)-(CfOF(1.0)>CfOF(2.0)); }
I64 CfM32() { return (CfOF(1.0)>CfOF(2.0))*CfOI(7); }
I64 CfM33() { return (CfOF(1.0)>CfOF(2.0))<<2; }
I64 CfM34() { return ~((CfOF(1.0)>CfOF(2.0))^CfOI(3)); }
I64 CfM35() { return !((CfOF(1.0)>CfOF(2.0))&CfOI(1)); }
I64 CfM36() { return (CfOF(1.0)>CfOF(2.0))==CfOI(1); }
I64 CfM37() { return (CfOF(1.0)>CfOF(2.0))<CfOI(1); }
I64 CfM38() { return -((CfOF(1.0)>CfOF(2.0))^CfOI(3)); }
I64 CfM39() { return ((CfOF(1.0)>CfOF(2.0))^CfOI(3))&-(CfOF(1.0)>CfOF(2.0)); }
I64 CfM40() { return !(((CfOF(1.0)>CfOF(2.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM41() { return (CfOF(1.0)>CfOF(2.0))/CfOI(1); }
I64 CfM42() { return ~~(CfOF(1.0)>CfOF(2.0)); }
I64 CfM43() { return !!(CfOF(1.0)>CfOF(2.0)); }
I64 CfM44() { return (CfOF(1.0)==CfOF(1.0)); }
I64 CfM45() { return ~(CfOF(1.0)==CfOF(1.0)); }
I64 CfM46() { return !(CfOF(1.0)==CfOF(1.0)); }
I64 CfM47() { return -(CfOF(1.0)==CfOF(1.0)); }
I64 CfM48() { return (CfOF(1.0)==CfOF(1.0))^CfOI(3); }
I64 CfM49() { return CfOI(3)^(CfOF(1.0)==CfOF(1.0)); }
I64 CfM50() { return (CfOF(1.0)==CfOF(1.0))&CfOI(3); }
I64 CfM51() { return (CfOF(1.0)==CfOF(1.0))|CfOI(4); }
I64 CfM52() { return (CfOF(1.0)==CfOF(1.0))+CfOI(1); }
I64 CfM53() { return CfOI(5)-(CfOF(1.0)==CfOF(1.0)); }
I64 CfM54() { return (CfOF(1.0)==CfOF(1.0))*CfOI(7); }
I64 CfM55() { return (CfOF(1.0)==CfOF(1.0))<<2; }
I64 CfM56() { return ~((CfOF(1.0)==CfOF(1.0))^CfOI(3)); }
I64 CfM57() { return !((CfOF(1.0)==CfOF(1.0))&CfOI(1)); }
I64 CfM58() { return (CfOF(1.0)==CfOF(1.0))==CfOI(1); }
I64 CfM59() { return (CfOF(1.0)==CfOF(1.0))<CfOI(1); }
I64 CfM60() { return -((CfOF(1.0)==CfOF(1.0))^CfOI(3)); }
I64 CfM61() { return ((CfOF(1.0)==CfOF(1.0))^CfOI(3))&-(CfOF(1.0)==CfOF(1.0)); }
I64 CfM62() { return !(((CfOF(1.0)==CfOF(1.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM63() { return (CfOF(1.0)==CfOF(1.0))/CfOI(1); }
I64 CfM64() { return ~~(CfOF(1.0)==CfOF(1.0)); }
I64 CfM65() { return !!(CfOF(1.0)==CfOF(1.0)); }
I64 CfM66() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM67() { return ~(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM68() { return !(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM69() { return -(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM70() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))^CfOI(3); }
I64 CfM71() { return CfOI(3)^(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM72() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))&CfOI(3); }
I64 CfM73() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))|CfOI(4); }
I64 CfM74() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))+CfOI(1); }
I64 CfM75() { return CfOI(5)-(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM76() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))*CfOI(7); }
I64 CfM77() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))<<2; }
I64 CfM78() { return ~((CfOF(0.5)<CfOF(1.0)<CfOF(2.0))^CfOI(3)); }
I64 CfM79() { return !((CfOF(0.5)<CfOF(1.0)<CfOF(2.0))&CfOI(1)); }
I64 CfM80() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))==CfOI(1); }
I64 CfM81() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))<CfOI(1); }
I64 CfM82() { return -((CfOF(0.5)<CfOF(1.0)<CfOF(2.0))^CfOI(3)); }
I64 CfM83() { return ((CfOF(0.5)<CfOF(1.0)<CfOF(2.0))^CfOI(3))&-(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM84() { return !(((CfOF(0.5)<CfOF(1.0)<CfOF(2.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM85() { return (CfOF(0.5)<CfOF(1.0)<CfOF(2.0))/CfOI(1); }
I64 CfM86() { return ~~(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM87() { return !!(CfOF(0.5)<CfOF(1.0)<CfOF(2.0)); }
I64 CfM88() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM89() { return ~(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM90() { return !(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM91() { return -(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM92() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))^CfOI(3); }
I64 CfM93() { return CfOI(3)^(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM94() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))&CfOI(3); }
I64 CfM95() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))|CfOI(4); }
I64 CfM96() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))+CfOI(1); }
I64 CfM97() { return CfOI(5)-(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM98() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))*CfOI(7); }
I64 CfM99() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))<<2; }
I64 CfM100() { return ~((CfOF(0.5)<CfOF(1.0)<CfOF(0.7))^CfOI(3)); }
I64 CfM101() { return !((CfOF(0.5)<CfOF(1.0)<CfOF(0.7))&CfOI(1)); }
I64 CfM102() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))==CfOI(1); }
I64 CfM103() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))<CfOI(1); }
I64 CfM104() { return -((CfOF(0.5)<CfOF(1.0)<CfOF(0.7))^CfOI(3)); }
I64 CfM105() { return ((CfOF(0.5)<CfOF(1.0)<CfOF(0.7))^CfOI(3))&-(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM106() { return !(((CfOF(0.5)<CfOF(1.0)<CfOF(0.7))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM107() { return (CfOF(0.5)<CfOF(1.0)<CfOF(0.7))/CfOI(1); }
I64 CfM108() { return ~~(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM109() { return !!(CfOF(0.5)<CfOF(1.0)<CfOF(0.7)); }
I64 CfM110() { return (CfOF(1.0) && CfOF(2.0)); }
I64 CfM111() { return ~(CfOF(1.0) && CfOF(2.0)); }
I64 CfM112() { return !(CfOF(1.0) && CfOF(2.0)); }
I64 CfM113() { return -(CfOF(1.0) && CfOF(2.0)); }
I64 CfM114() { return (CfOF(1.0) && CfOF(2.0))^CfOI(3); }
I64 CfM115() { return CfOI(3)^(CfOF(1.0) && CfOF(2.0)); }
I64 CfM116() { return (CfOF(1.0) && CfOF(2.0))&CfOI(3); }
I64 CfM117() { return (CfOF(1.0) && CfOF(2.0))|CfOI(4); }
I64 CfM118() { return (CfOF(1.0) && CfOF(2.0))+CfOI(1); }
I64 CfM119() { return CfOI(5)-(CfOF(1.0) && CfOF(2.0)); }
I64 CfM120() { return (CfOF(1.0) && CfOF(2.0))*CfOI(7); }
I64 CfM121() { return (CfOF(1.0) && CfOF(2.0))<<2; }
I64 CfM122() { return ~((CfOF(1.0) && CfOF(2.0))^CfOI(3)); }
I64 CfM123() { return !((CfOF(1.0) && CfOF(2.0))&CfOI(1)); }
I64 CfM124() { return (CfOF(1.0) && CfOF(2.0))==CfOI(1); }
I64 CfM125() { return (CfOF(1.0) && CfOF(2.0))<CfOI(1); }
I64 CfM126() { return -((CfOF(1.0) && CfOF(2.0))^CfOI(3)); }
I64 CfM127() { return ((CfOF(1.0) && CfOF(2.0))^CfOI(3))&-(CfOF(1.0) && CfOF(2.0)); }
I64 CfM128() { return !(((CfOF(1.0) && CfOF(2.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM129() { return (CfOF(1.0) && CfOF(2.0))/CfOI(1); }
I64 CfM130() { return ~~(CfOF(1.0) && CfOF(2.0)); }
I64 CfM131() { return !!(CfOF(1.0) && CfOF(2.0)); }
I64 CfM132() { return (CfOF(0.0) || CfOF(0.0)); }
I64 CfM133() { return ~(CfOF(0.0) || CfOF(0.0)); }
I64 CfM134() { return !(CfOF(0.0) || CfOF(0.0)); }
I64 CfM135() { return -(CfOF(0.0) || CfOF(0.0)); }
I64 CfM136() { return (CfOF(0.0) || CfOF(0.0))^CfOI(3); }
I64 CfM137() { return CfOI(3)^(CfOF(0.0) || CfOF(0.0)); }
I64 CfM138() { return (CfOF(0.0) || CfOF(0.0))&CfOI(3); }
I64 CfM139() { return (CfOF(0.0) || CfOF(0.0))|CfOI(4); }
I64 CfM140() { return (CfOF(0.0) || CfOF(0.0))+CfOI(1); }
I64 CfM141() { return CfOI(5)-(CfOF(0.0) || CfOF(0.0)); }
I64 CfM142() { return (CfOF(0.0) || CfOF(0.0))*CfOI(7); }
I64 CfM143() { return (CfOF(0.0) || CfOF(0.0))<<2; }
I64 CfM144() { return ~((CfOF(0.0) || CfOF(0.0))^CfOI(3)); }
I64 CfM145() { return !((CfOF(0.0) || CfOF(0.0))&CfOI(1)); }
I64 CfM146() { return (CfOF(0.0) || CfOF(0.0))==CfOI(1); }
I64 CfM147() { return (CfOF(0.0) || CfOF(0.0))<CfOI(1); }
I64 CfM148() { return -((CfOF(0.0) || CfOF(0.0))^CfOI(3)); }
I64 CfM149() { return ((CfOF(0.0) || CfOF(0.0))^CfOI(3))&-(CfOF(0.0) || CfOF(0.0)); }
I64 CfM150() { return !(((CfOF(0.0) || CfOF(0.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM151() { return (CfOF(0.0) || CfOF(0.0))/CfOI(1); }
I64 CfM152() { return ~~(CfOF(0.0) || CfOF(0.0)); }
I64 CfM153() { return !!(CfOF(0.0) || CfOF(0.0)); }
I64 CfM154() { return (CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM155() { return ~(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM156() { return !(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM157() { return -(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM158() { return (CfOF(1.0) ^^ CfOF(0.0))^CfOI(3); }
I64 CfM159() { return CfOI(3)^(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM160() { return (CfOF(1.0) ^^ CfOF(0.0))&CfOI(3); }
I64 CfM161() { return (CfOF(1.0) ^^ CfOF(0.0))|CfOI(4); }
I64 CfM162() { return (CfOF(1.0) ^^ CfOF(0.0))+CfOI(1); }
I64 CfM163() { return CfOI(5)-(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM164() { return (CfOF(1.0) ^^ CfOF(0.0))*CfOI(7); }
I64 CfM165() { return (CfOF(1.0) ^^ CfOF(0.0))<<2; }
I64 CfM166() { return ~((CfOF(1.0) ^^ CfOF(0.0))^CfOI(3)); }
I64 CfM167() { return !((CfOF(1.0) ^^ CfOF(0.0))&CfOI(1)); }
I64 CfM168() { return (CfOF(1.0) ^^ CfOF(0.0))==CfOI(1); }
I64 CfM169() { return (CfOF(1.0) ^^ CfOF(0.0))<CfOI(1); }
I64 CfM170() { return -((CfOF(1.0) ^^ CfOF(0.0))^CfOI(3)); }
I64 CfM171() { return ((CfOF(1.0) ^^ CfOF(0.0))^CfOI(3))&-(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM172() { return !(((CfOF(1.0) ^^ CfOF(0.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM173() { return (CfOF(1.0) ^^ CfOF(0.0))/CfOI(1); }
I64 CfM174() { return ~~(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM175() { return !!(CfOF(1.0) ^^ CfOF(0.0)); }
I64 CfM176() { return (!CfOF(0.0)); }
I64 CfM177() { return ~(!CfOF(0.0)); }
I64 CfM178() { return !(!CfOF(0.0)); }
I64 CfM179() { return -(!CfOF(0.0)); }
I64 CfM180() { return (!CfOF(0.0))^CfOI(3); }
I64 CfM181() { return CfOI(3)^(!CfOF(0.0)); }
I64 CfM182() { return (!CfOF(0.0))&CfOI(3); }
I64 CfM183() { return (!CfOF(0.0))|CfOI(4); }
I64 CfM184() { return (!CfOF(0.0))+CfOI(1); }
I64 CfM185() { return CfOI(5)-(!CfOF(0.0)); }
I64 CfM186() { return (!CfOF(0.0))*CfOI(7); }
I64 CfM187() { return (!CfOF(0.0))<<2; }
I64 CfM188() { return ~((!CfOF(0.0))^CfOI(3)); }
I64 CfM189() { return !((!CfOF(0.0))&CfOI(1)); }
I64 CfM190() { return (!CfOF(0.0))==CfOI(1); }
I64 CfM191() { return (!CfOF(0.0))<CfOI(1); }
I64 CfM192() { return -((!CfOF(0.0))^CfOI(3)); }
I64 CfM193() { return ((!CfOF(0.0))^CfOI(3))&-(!CfOF(0.0)); }
I64 CfM194() { return !(((!CfOF(0.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM195() { return (!CfOF(0.0))/CfOI(1); }
I64 CfM196() { return ~~(!CfOF(0.0)); }
I64 CfM197() { return !!(!CfOF(0.0)); }
I64 CfM198() { return (!CfOF(2.0)); }
I64 CfM199() { return ~(!CfOF(2.0)); }
I64 CfM200() { return !(!CfOF(2.0)); }
I64 CfM201() { return -(!CfOF(2.0)); }
I64 CfM202() { return (!CfOF(2.0))^CfOI(3); }
I64 CfM203() { return CfOI(3)^(!CfOF(2.0)); }
I64 CfM204() { return (!CfOF(2.0))&CfOI(3); }
I64 CfM205() { return (!CfOF(2.0))|CfOI(4); }
I64 CfM206() { return (!CfOF(2.0))+CfOI(1); }
I64 CfM207() { return CfOI(5)-(!CfOF(2.0)); }
I64 CfM208() { return (!CfOF(2.0))*CfOI(7); }
I64 CfM209() { return (!CfOF(2.0))<<2; }
I64 CfM210() { return ~((!CfOF(2.0))^CfOI(3)); }
I64 CfM211() { return !((!CfOF(2.0))&CfOI(1)); }
I64 CfM212() { return (!CfOF(2.0))==CfOI(1); }
I64 CfM213() { return (!CfOF(2.0))<CfOI(1); }
I64 CfM214() { return -((!CfOF(2.0))^CfOI(3)); }
I64 CfM215() { return ((!CfOF(2.0))^CfOI(3))&-(!CfOF(2.0)); }
I64 CfM216() { return !(((!CfOF(2.0))^CfOI(3))&-(CfOI(0) && CfOI(1))); }
I64 CfM217() { return (!CfOF(2.0))/CfOI(1); }
I64 CfM218() { return ~~(!CfOF(2.0)); }
I64 CfM219() { return !!(!CfOF(2.0)); }
I64 CfP14() { I64 *p=NULL,*q=1; return !p; }
I64 CfP15() { I64 *p=NULL,*q=1; return ~(CfOI(1)<CfOI(2)<CfOI(3)); }

U0 CfF64()
{
  CfCheck("(OF(2.0)>OF(1.0))",CfM0,0x1);
  CfCheck("~(OF(2.0)>OF(1.0))",CfM1,0xFFFFFFFFFFFFFFFE);
  CfCheck("!(OF(2.0)>OF(1.0))",CfM2,0x0);
  CfCheck("-(OF(2.0)>OF(1.0))",CfM3,0xFFFFFFFFFFFFFFFF);
  CfCheck("(OF(2.0)>OF(1.0))^OI(3)",CfM4,0x2);
  CfCheck("OI(3)^(OF(2.0)>OF(1.0))",CfM5,0x2);
  CfCheck("(OF(2.0)>OF(1.0))&OI(3)",CfM6,0x1);
  CfCheck("(OF(2.0)>OF(1.0))|OI(4)",CfM7,0x5);
  CfCheck("(OF(2.0)>OF(1.0))+OI(1)",CfM8,0x2);
  CfCheck("OI(5)-(OF(2.0)>OF(1.0))",CfM9,0x4);
  CfCheck("(OF(2.0)>OF(1.0))*OI(7)",CfM10,0x7);
  CfCheck("(OF(2.0)>OF(1.0))<<2",CfM11,0x4);
  CfCheck("~((OF(2.0)>OF(1.0))^OI(3))",CfM12,0xFFFFFFFFFFFFFFFD);
  CfCheck("!((OF(2.0)>OF(1.0))&OI(1))",CfM13,0x0);
  CfCheck("(OF(2.0)>OF(1.0))==OI(1)",CfM14,0x1);
  CfCheck("(OF(2.0)>OF(1.0))<OI(1)",CfM15,0x0);
  CfCheck("-((OF(2.0)>OF(1.0))^OI(3))",CfM16,0xFFFFFFFFFFFFFFFE);
  CfCheck("((OF(2.0)>OF(1.0))^OI(3))&-(OF(2.0)>OF(1.0))",CfM17,0x2);
  CfCheck("!(((OF(2.0)>OF(1.0))^OI(3))&-(OI(0) && OI(1)))",CfM18,0x1);
  CfCheck("(OF(2.0)>OF(1.0))/OI(1)",CfM19,0x1);
  CfCheck("~~(OF(2.0)>OF(1.0))",CfM20,0x1);
  CfCheck("!!(OF(2.0)>OF(1.0))",CfM21,0x1);
  CfCheck("(OF(1.0)>OF(2.0))",CfM22,0x0);
  CfCheck("~(OF(1.0)>OF(2.0))",CfM23,0xFFFFFFFFFFFFFFFF);
  CfCheck("!(OF(1.0)>OF(2.0))",CfM24,0x1);
  CfCheck("-(OF(1.0)>OF(2.0))",CfM25,0x0);
  CfCheck("(OF(1.0)>OF(2.0))^OI(3)",CfM26,0x3);
  CfCheck("OI(3)^(OF(1.0)>OF(2.0))",CfM27,0x3);
  CfCheck("(OF(1.0)>OF(2.0))&OI(3)",CfM28,0x0);
  CfCheck("(OF(1.0)>OF(2.0))|OI(4)",CfM29,0x4);
  CfCheck("(OF(1.0)>OF(2.0))+OI(1)",CfM30,0x1);
  CfCheck("OI(5)-(OF(1.0)>OF(2.0))",CfM31,0x5);
  CfCheck("(OF(1.0)>OF(2.0))*OI(7)",CfM32,0x0);
  CfCheck("(OF(1.0)>OF(2.0))<<2",CfM33,0x0);
  CfCheck("~((OF(1.0)>OF(2.0))^OI(3))",CfM34,0xFFFFFFFFFFFFFFFC);
  CfCheck("!((OF(1.0)>OF(2.0))&OI(1))",CfM35,0x1);
  CfCheck("(OF(1.0)>OF(2.0))==OI(1)",CfM36,0x0);
  CfCheck("(OF(1.0)>OF(2.0))<OI(1)",CfM37,0x1);
  CfCheck("-((OF(1.0)>OF(2.0))^OI(3))",CfM38,0xFFFFFFFFFFFFFFFD);
  CfCheck("((OF(1.0)>OF(2.0))^OI(3))&-(OF(1.0)>OF(2.0))",CfM39,0x0);
  CfCheck("!(((OF(1.0)>OF(2.0))^OI(3))&-(OI(0) && OI(1)))",CfM40,0x1);
  CfCheck("(OF(1.0)>OF(2.0))/OI(1)",CfM41,0x0);
  CfCheck("~~(OF(1.0)>OF(2.0))",CfM42,0x0);
  CfCheck("!!(OF(1.0)>OF(2.0))",CfM43,0x0);
  CfCheck("(OF(1.0)==OF(1.0))",CfM44,0x1);
  CfCheck("~(OF(1.0)==OF(1.0))",CfM45,0xFFFFFFFFFFFFFFFE);
  CfCheck("!(OF(1.0)==OF(1.0))",CfM46,0x0);
  CfCheck("-(OF(1.0)==OF(1.0))",CfM47,0xFFFFFFFFFFFFFFFF);
  CfCheck("(OF(1.0)==OF(1.0))^OI(3)",CfM48,0x2);
  CfCheck("OI(3)^(OF(1.0)==OF(1.0))",CfM49,0x2);
  CfCheck("(OF(1.0)==OF(1.0))&OI(3)",CfM50,0x1);
  CfCheck("(OF(1.0)==OF(1.0))|OI(4)",CfM51,0x5);
  CfCheck("(OF(1.0)==OF(1.0))+OI(1)",CfM52,0x2);
  CfCheck("OI(5)-(OF(1.0)==OF(1.0))",CfM53,0x4);
  CfCheck("(OF(1.0)==OF(1.0))*OI(7)",CfM54,0x7);
  CfCheck("(OF(1.0)==OF(1.0))<<2",CfM55,0x4);
  CfCheck("~((OF(1.0)==OF(1.0))^OI(3))",CfM56,0xFFFFFFFFFFFFFFFD);
  CfCheck("!((OF(1.0)==OF(1.0))&OI(1))",CfM57,0x0);
  CfCheck("(OF(1.0)==OF(1.0))==OI(1)",CfM58,0x1);
  CfCheck("(OF(1.0)==OF(1.0))<OI(1)",CfM59,0x0);
  CfCheck("-((OF(1.0)==OF(1.0))^OI(3))",CfM60,0xFFFFFFFFFFFFFFFE);
  CfCheck("((OF(1.0)==OF(1.0))^OI(3))&-(OF(1.0)==OF(1.0))",CfM61,0x2);
  CfCheck("!(((OF(1.0)==OF(1.0))^OI(3))&-(OI(0) && OI(1)))",CfM62,0x1);
  CfCheck("(OF(1.0)==OF(1.0))/OI(1)",CfM63,0x1);
  CfCheck("~~(OF(1.0)==OF(1.0))",CfM64,0x1);
  CfCheck("!!(OF(1.0)==OF(1.0))",CfM65,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))",CfM66,0x1);
  CfCheck("~(OF(0.5)<OF(1.0)<OF(2.0))",CfM67,0xFFFFFFFFFFFFFFFE);
  CfCheck("!(OF(0.5)<OF(1.0)<OF(2.0))",CfM68,0x0);
  CfCheck("-(OF(0.5)<OF(1.0)<OF(2.0))",CfM69,0xFFFFFFFFFFFFFFFF);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))^OI(3)",CfM70,0x2);
  CfCheck("OI(3)^(OF(0.5)<OF(1.0)<OF(2.0))",CfM71,0x2);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))&OI(3)",CfM72,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))|OI(4)",CfM73,0x5);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))+OI(1)",CfM74,0x2);
  CfCheck("OI(5)-(OF(0.5)<OF(1.0)<OF(2.0))",CfM75,0x4);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))*OI(7)",CfM76,0x7);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))<<2",CfM77,0x4);
  CfCheck("~((OF(0.5)<OF(1.0)<OF(2.0))^OI(3))",CfM78,0xFFFFFFFFFFFFFFFD);
  CfCheck("!((OF(0.5)<OF(1.0)<OF(2.0))&OI(1))",CfM79,0x0);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))==OI(1)",CfM80,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))<OI(1)",CfM81,0x0);
  CfCheck("-((OF(0.5)<OF(1.0)<OF(2.0))^OI(3))",CfM82,0xFFFFFFFFFFFFFFFE);
  CfCheck("((OF(0.5)<OF(1.0)<OF(2.0))^OI(3))&-(OF(0.5)<OF(1.0)<OF(2.0))",CfM83,0x2);
  CfCheck("!(((OF(0.5)<OF(1.0)<OF(2.0))^OI(3))&-(OI(0) && OI(1)))",CfM84,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(2.0))/OI(1)",CfM85,0x1);
  CfCheck("~~(OF(0.5)<OF(1.0)<OF(2.0))",CfM86,0x1);
  CfCheck("!!(OF(0.5)<OF(1.0)<OF(2.0))",CfM87,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))",CfM88,0x0);
  CfCheck("~(OF(0.5)<OF(1.0)<OF(0.7))",CfM89,0xFFFFFFFFFFFFFFFF);
  CfCheck("!(OF(0.5)<OF(1.0)<OF(0.7))",CfM90,0x1);
  CfCheck("-(OF(0.5)<OF(1.0)<OF(0.7))",CfM91,0x0);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))^OI(3)",CfM92,0x3);
  CfCheck("OI(3)^(OF(0.5)<OF(1.0)<OF(0.7))",CfM93,0x3);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))&OI(3)",CfM94,0x0);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))|OI(4)",CfM95,0x4);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))+OI(1)",CfM96,0x1);
  CfCheck("OI(5)-(OF(0.5)<OF(1.0)<OF(0.7))",CfM97,0x5);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))*OI(7)",CfM98,0x0);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))<<2",CfM99,0x0);
  CfCheck("~((OF(0.5)<OF(1.0)<OF(0.7))^OI(3))",CfM100,0xFFFFFFFFFFFFFFFC);
  CfCheck("!((OF(0.5)<OF(1.0)<OF(0.7))&OI(1))",CfM101,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))==OI(1)",CfM102,0x0);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))<OI(1)",CfM103,0x1);
  CfCheck("-((OF(0.5)<OF(1.0)<OF(0.7))^OI(3))",CfM104,0xFFFFFFFFFFFFFFFD);
  CfCheck("((OF(0.5)<OF(1.0)<OF(0.7))^OI(3))&-(OF(0.5)<OF(1.0)<OF(0.7))",CfM105,0x0);
  CfCheck("!(((OF(0.5)<OF(1.0)<OF(0.7))^OI(3))&-(OI(0) && OI(1)))",CfM106,0x1);
  CfCheck("(OF(0.5)<OF(1.0)<OF(0.7))/OI(1)",CfM107,0x0);
  CfCheck("~~(OF(0.5)<OF(1.0)<OF(0.7))",CfM108,0x0);
  CfCheck("!!(OF(0.5)<OF(1.0)<OF(0.7))",CfM109,0x0);
  CfCheck("(OF(1.0) && OF(2.0))",CfM110,0x1);
  CfCheck("~(OF(1.0) && OF(2.0))",CfM111,0xFFFFFFFFFFFFFFFE);
  CfCheck("!(OF(1.0) && OF(2.0))",CfM112,0x0);
  CfCheck("-(OF(1.0) && OF(2.0))",CfM113,0xFFFFFFFFFFFFFFFF);
  CfCheck("(OF(1.0) && OF(2.0))^OI(3)",CfM114,0x2);
  CfCheck("OI(3)^(OF(1.0) && OF(2.0))",CfM115,0x2);
  CfCheck("(OF(1.0) && OF(2.0))&OI(3)",CfM116,0x1);
  CfCheck("(OF(1.0) && OF(2.0))|OI(4)",CfM117,0x5);
  CfCheck("(OF(1.0) && OF(2.0))+OI(1)",CfM118,0x2);
  CfCheck("OI(5)-(OF(1.0) && OF(2.0))",CfM119,0x4);
  CfCheck("(OF(1.0) && OF(2.0))*OI(7)",CfM120,0x7);
  CfCheck("(OF(1.0) && OF(2.0))<<2",CfM121,0x4);
  CfCheck("~((OF(1.0) && OF(2.0))^OI(3))",CfM122,0xFFFFFFFFFFFFFFFD);
  CfCheck("!((OF(1.0) && OF(2.0))&OI(1))",CfM123,0x0);
  CfCheck("(OF(1.0) && OF(2.0))==OI(1)",CfM124,0x1);
  CfCheck("(OF(1.0) && OF(2.0))<OI(1)",CfM125,0x0);
  CfCheck("-((OF(1.0) && OF(2.0))^OI(3))",CfM126,0xFFFFFFFFFFFFFFFE);
  CfCheck("((OF(1.0) && OF(2.0))^OI(3))&-(OF(1.0) && OF(2.0))",CfM127,0x2);
  CfCheck("!(((OF(1.0) && OF(2.0))^OI(3))&-(OI(0) && OI(1)))",CfM128,0x1);
  CfCheck("(OF(1.0) && OF(2.0))/OI(1)",CfM129,0x1);
  CfCheck("~~(OF(1.0) && OF(2.0))",CfM130,0x1);
  CfCheck("!!(OF(1.0) && OF(2.0))",CfM131,0x1);
  CfCheck("(OF(0.0) || OF(0.0))",CfM132,0x0);
  CfCheck("~(OF(0.0) || OF(0.0))",CfM133,0xFFFFFFFFFFFFFFFF);
  CfCheck("!(OF(0.0) || OF(0.0))",CfM134,0x1);
  CfCheck("-(OF(0.0) || OF(0.0))",CfM135,0x0);
  CfCheck("(OF(0.0) || OF(0.0))^OI(3)",CfM136,0x3);
  CfCheck("OI(3)^(OF(0.0) || OF(0.0))",CfM137,0x3);
  CfCheck("(OF(0.0) || OF(0.0))&OI(3)",CfM138,0x0);
  CfCheck("(OF(0.0) || OF(0.0))|OI(4)",CfM139,0x4);
  CfCheck("(OF(0.0) || OF(0.0))+OI(1)",CfM140,0x1);
  CfCheck("OI(5)-(OF(0.0) || OF(0.0))",CfM141,0x5);
  CfCheck("(OF(0.0) || OF(0.0))*OI(7)",CfM142,0x0);
  CfCheck("(OF(0.0) || OF(0.0))<<2",CfM143,0x0);
  CfCheck("~((OF(0.0) || OF(0.0))^OI(3))",CfM144,0xFFFFFFFFFFFFFFFC);
  CfCheck("!((OF(0.0) || OF(0.0))&OI(1))",CfM145,0x1);
  CfCheck("(OF(0.0) || OF(0.0))==OI(1)",CfM146,0x0);
  CfCheck("(OF(0.0) || OF(0.0))<OI(1)",CfM147,0x1);
  CfCheck("-((OF(0.0) || OF(0.0))^OI(3))",CfM148,0xFFFFFFFFFFFFFFFD);
  CfCheck("((OF(0.0) || OF(0.0))^OI(3))&-(OF(0.0) || OF(0.0))",CfM149,0x0);
  CfCheck("!(((OF(0.0) || OF(0.0))^OI(3))&-(OI(0) && OI(1)))",CfM150,0x1);
  CfCheck("(OF(0.0) || OF(0.0))/OI(1)",CfM151,0x0);
  CfCheck("~~(OF(0.0) || OF(0.0))",CfM152,0x0);
  CfCheck("!!(OF(0.0) || OF(0.0))",CfM153,0x0);
  CfCheck("(OF(1.0) ^^ OF(0.0))",CfM154,0x1);
  CfCheck("~(OF(1.0) ^^ OF(0.0))",CfM155,0xFFFFFFFFFFFFFFFE);
  CfCheck("!(OF(1.0) ^^ OF(0.0))",CfM156,0x0);
  CfCheck("-(OF(1.0) ^^ OF(0.0))",CfM157,0xFFFFFFFFFFFFFFFF);
  CfCheck("(OF(1.0) ^^ OF(0.0))^OI(3)",CfM158,0x2);
  CfCheck("OI(3)^(OF(1.0) ^^ OF(0.0))",CfM159,0x2);
  CfCheck("(OF(1.0) ^^ OF(0.0))&OI(3)",CfM160,0x1);
  CfCheck("(OF(1.0) ^^ OF(0.0))|OI(4)",CfM161,0x5);
  CfCheck("(OF(1.0) ^^ OF(0.0))+OI(1)",CfM162,0x2);
  CfCheck("OI(5)-(OF(1.0) ^^ OF(0.0))",CfM163,0x4);
  CfCheck("(OF(1.0) ^^ OF(0.0))*OI(7)",CfM164,0x7);
  CfCheck("(OF(1.0) ^^ OF(0.0))<<2",CfM165,0x4);
  CfCheck("~((OF(1.0) ^^ OF(0.0))^OI(3))",CfM166,0xFFFFFFFFFFFFFFFD);
  CfCheck("!((OF(1.0) ^^ OF(0.0))&OI(1))",CfM167,0x0);
  CfCheck("(OF(1.0) ^^ OF(0.0))==OI(1)",CfM168,0x1);
  CfCheck("(OF(1.0) ^^ OF(0.0))<OI(1)",CfM169,0x0);
  CfCheck("-((OF(1.0) ^^ OF(0.0))^OI(3))",CfM170,0xFFFFFFFFFFFFFFFE);
  CfCheck("((OF(1.0) ^^ OF(0.0))^OI(3))&-(OF(1.0) ^^ OF(0.0))",CfM171,0x2);
  CfCheck("!(((OF(1.0) ^^ OF(0.0))^OI(3))&-(OI(0) && OI(1)))",CfM172,0x1);
  CfCheck("(OF(1.0) ^^ OF(0.0))/OI(1)",CfM173,0x1);
  CfCheck("~~(OF(1.0) ^^ OF(0.0))",CfM174,0x1);
  CfCheck("!!(OF(1.0) ^^ OF(0.0))",CfM175,0x1);
  CfCheck("(!OF(0.0))",CfM176,0x1);
  CfCheck("~(!OF(0.0))",CfM177,0xFFFFFFFFFFFFFFFE);
  CfCheck("!(!OF(0.0))",CfM178,0x0);
  CfCheck("-(!OF(0.0))",CfM179,0xFFFFFFFFFFFFFFFF);
  CfCheck("(!OF(0.0))^OI(3)",CfM180,0x2);
  CfCheck("OI(3)^(!OF(0.0))",CfM181,0x2);
  CfCheck("(!OF(0.0))&OI(3)",CfM182,0x1);
  CfCheck("(!OF(0.0))|OI(4)",CfM183,0x5);
  CfCheck("(!OF(0.0))+OI(1)",CfM184,0x2);
  CfCheck("OI(5)-(!OF(0.0))",CfM185,0x4);
  CfCheck("(!OF(0.0))*OI(7)",CfM186,0x7);
  CfCheck("(!OF(0.0))<<2",CfM187,0x4);
  CfCheck("~((!OF(0.0))^OI(3))",CfM188,0xFFFFFFFFFFFFFFFD);
  CfCheck("!((!OF(0.0))&OI(1))",CfM189,0x0);
  CfCheck("(!OF(0.0))==OI(1)",CfM190,0x1);
  CfCheck("(!OF(0.0))<OI(1)",CfM191,0x0);
  CfCheck("-((!OF(0.0))^OI(3))",CfM192,0xFFFFFFFFFFFFFFFE);
  CfCheck("((!OF(0.0))^OI(3))&-(!OF(0.0))",CfM193,0x2);
  CfCheck("!(((!OF(0.0))^OI(3))&-(OI(0) && OI(1)))",CfM194,0x1);
  CfCheck("(!OF(0.0))/OI(1)",CfM195,0x1);
  CfCheck("~~(!OF(0.0))",CfM196,0x1);
  CfCheck("!!(!OF(0.0))",CfM197,0x1);
  CfCheck("(!OF(2.0))",CfM198,0x0);
  CfCheck("~(!OF(2.0))",CfM199,0xFFFFFFFFFFFFFFFF);
  CfCheck("!(!OF(2.0))",CfM200,0x1);
  CfCheck("-(!OF(2.0))",CfM201,0x0);
  CfCheck("(!OF(2.0))^OI(3)",CfM202,0x3);
  CfCheck("OI(3)^(!OF(2.0))",CfM203,0x3);
  CfCheck("(!OF(2.0))&OI(3)",CfM204,0x0);
  CfCheck("(!OF(2.0))|OI(4)",CfM205,0x4);
  CfCheck("(!OF(2.0))+OI(1)",CfM206,0x1);
  CfCheck("OI(5)-(!OF(2.0))",CfM207,0x5);
  CfCheck("(!OF(2.0))*OI(7)",CfM208,0x0);
  CfCheck("(!OF(2.0))<<2",CfM209,0x0);
  CfCheck("~((!OF(2.0))^OI(3))",CfM210,0xFFFFFFFFFFFFFFFC);
  CfCheck("!((!OF(2.0))&OI(1))",CfM211,0x1);
  CfCheck("(!OF(2.0))==OI(1)",CfM212,0x0);
  CfCheck("(!OF(2.0))<OI(1)",CfM213,0x1);
  CfCheck("-((!OF(2.0))^OI(3))",CfM214,0xFFFFFFFFFFFFFFFD);
  CfCheck("((!OF(2.0))^OI(3))&-(!OF(2.0))",CfM215,0x0);
  CfCheck("!(((!OF(2.0))^OI(3))&-(OI(0) && OI(1)))",CfM216,0x1);
  CfCheck("(!OF(2.0))/OI(1)",CfM217,0x0);
  CfCheck("~~(!OF(2.0))",CfM218,0x0);
  CfCheck("!!(!OF(2.0))",CfM219,0x0);
  CfCheck("!p (pointer p)",CfP14,0x1);
  CfCheck("~(OI(1)<OI(2)<OI(3)) (pointer p)",CfP15,0xFFFFFFFFFFFFFFFE);
}
CfF64;
