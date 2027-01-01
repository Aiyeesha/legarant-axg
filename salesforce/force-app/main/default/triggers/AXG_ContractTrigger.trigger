trigger AXG_ContractTrigger on Contract (before insert) {
    AXG_IdGeneratorHandler.generateContractExternalIds(Trigger.new);
}
