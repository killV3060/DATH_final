const express = require('express');
const router = express.Router();
const controller = require('../controllers/review.controller');
const { verifyToken } = require('../middleware/auth.jwt');
const validator = require('../middleware/validator');

// [UC05.1] Get all reviews and replies
router.get(
  '/:productId',
  [
    validator.idParamRule('productId'), 
    validator.validate
  ],
  controller.getReviewsForProduct
);

// [UC05.1] Submit a new top-level review
router.post(
  '/',
  [
    verifyToken,              
    validator.reviewRules(),  
    validator.validate
  ],
  controller.submitReview
);

// [UC05.2] Submit a reply to a review
router.post(
  '/:id/reply',
  [
    verifyToken,              
    validator.idParamRule('id'), 
    validator.replyRules(),   
    validator.validate
  ],
  controller.submitReply
);

module.exports = router;