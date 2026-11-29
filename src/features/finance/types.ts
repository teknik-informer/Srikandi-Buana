export type AccountType = "aset" | "kewajiban" | "ekuitas" | "pendapatan" | "beban";

export interface Account {
  code: string;
  name: string;
  type: AccountType;
  normal: "debit" | "kredit";
  group: string;
  protected?: boolean;
  note?: string;
}
