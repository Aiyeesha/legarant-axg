trigger AXG_AccountTrigger on Account (before insert) {
    AXG_IdGeneratorHandler.generateAccountExternalIds(Trigger.new);
}
