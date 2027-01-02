//MakeAccounts.HC - loads what reads, writes and checks the accounts (docs/PROTECTION.md, "Accounts").
//NOTHING LOADS THIS AT THE START YET. So far only tools/tests/accounts_vm.py does.
//Without a network (safe mode) the random numbers and the checksum aren't there yet: then they come from here.
Cd(__DIR__);;
#exe {
  if (!HashFind("NetRand",adam_task->hash_table,HTT_FUN)) StreamPrint("#include \"::/System/Network/NetRand\"\n");
  if (!HashFind("Sha256",adam_task->hash_table,HTT_FUN)) StreamPrint("#include \"::/System/Network/Ssh/Sha256\"\n");
};
#include "Argon2"
#include "Accounts"
