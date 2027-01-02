//MakeHelp.HC - help pages for the parts we added. MakeDrivers.HC loads this.
//
//  Guide;		//The first page
//  Guide("Network");	//One page
//
//HOW IT WORKS: each page is a DolDoc file (.DD) in this folder. Pages link to each other with a
//macro that calls Guide(), so they work wherever the folder is.
//
//F1 opens HelpIndex.DD, which links to every page. The #help_file lines below put our pages in the
//searchable index too, next to the functions.
//
//HOW TO ADD A PAGE: write Name.DD here, add a #help_file line below, link to it from Guide.DD
//and HelpIndex.DD. tools/tests/test_help.py finds links, paths and names that are gone.
//In a .DD file, a dollar sign begins a command. Write two for a real one.

Cd(__DIR__);;

#help_index "Settings"
#help_file "Settings"
#help_index "Network"
#help_file "Network"
#help_index "Devices;Display"
#help_file "Display"
#help_index "Devices;Sound"
#help_file "Sound"
#help_index "Devices"
#help_file "Drivers"
#help_index "Desktop"
#help_file "Desktop"
#help_index "Programs"
#help_file "Programs"
#help_file "CommandPrompt"
#help_file "Terminal"
#help_file "Develop"
#help_index "Install"
#help_file "Upgrade"
#help_index "Help"

U8 *guide_dir=StrNew(__DIR__);	//Remember where the pages are

public U0 Guide(U8 *page="Guide")
{//Show a help page in its own window. ESC closes it.
  U8 *name=MStrPrint("%s/%s.DD",guide_dir,page);
  if (FileFind(name))
    PopUpPrint("WinTallNew;WinTitle(\"Help: %$$Q\");WinSize(17,75,10,46);"
	  "Type(\"%$$Q\");DocTop;View;",page,name);
  else
    PopUpOk("That help page doesn't exist.");
  Free(name);
}

U0 GuidePic(CDC *dc,I64 x,I64 y,I64)
{//For the Settings folder: a book with a question mark
  IcwBox(dc,x+14,y+1,38,38,BLACK);
  IcwBox(dc,x+15,y+2,36,36,RED);
  IcwBox(dc,x+15,y+2,4,36,BROWN);
  IcwBox(dc,x+20,y+34,30,3,WHITE);
  IcwBox(dc,x+28,y+8,12,4,WHITE);
  IcwBox(dc,x+26,y+10,4,4,WHITE);
  IcwBox(dc,x+38,y+10,4,7,WHITE);
  IcwBox(dc,x+34,y+16,6,3,WHITE);
  IcwBox(dc,x+32,y+18,4,5,WHITE);
  IcwBox(dc,x+32,y+26,4,4,WHITE);
}

U0 GuideOpen(I64)
{//In the Control Panel's own window
  U8 *name=MStrPrint("%s/Guide.DD",guide_dir);
  Type(name);
  DocTop;
  View;
  Free(name);
}
SettingAdd("Help","How to use all of this",&GuidePic,&GuideOpen);
