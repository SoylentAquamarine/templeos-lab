//MakeAccounts.HC - loads what reads, writes and checks the accounts (docs/PROTECTION.md, "Accounts").
//StartUp/Once.HC does this, and only on a computer that has accounts.
//Without a network (safe mode) the random numbers and the checksum aren't there yet: then they come from here.
//ONLY ONCE, AND IN ADAM: a second copy would have a lock of its own, and two tasks could write at the same time. Somebody
//else who includes this gets the one in Adam.
#exe {
  if (!HashFind("AcctCheck",adam_task->hash_table,HTT_FUN)) {
    if (Fs!=adam_task) Adam("#include \"::/System/Accounts/MakeAccounts\";");
    else {
      if (!HashFind("NetRand",adam_task->hash_table,HTT_FUN)) StreamPrint("#include \"::/System/Network/NetRand\"\n");
      if (!HashFind("Sha256",adam_task->hash_table,HTT_FUN)) StreamPrint("#include \"::/System/Network/Ssh/Sha256\"\n");
      StreamPrint("#include \"::/System/Accounts/Argon2\"\n#include \"::/System/Accounts/Accounts\"\n"
	    "#include \"::/System/Accounts/DevMode\"\n"
	    "#include \"::/System/Accounts/Who\"\n#include \"::/System/Accounts/Login\"\n");
    }
  }
};
